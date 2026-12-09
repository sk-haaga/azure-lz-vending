// legacy-app stands in for an application that each customer used to run on
// its own virtual machine. The migration keeps its contract with the outside
// world: settings come from the environment and secrets are files in a
// directory. On the VM an installer wrote those files; on AKS the Secrets
// Store CSI driver mounts them from the installation's Key Vault.
//
// Its data moves from the VM's database to the installation's own PostgreSQL
// server, which it signs in to with its managed identity: no password.
//
// Commands:
//
//	legacy-app                       serve HTTP
//	legacy-app import <export.csv>   load an export, verify it, print a report
package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
)

// version is set at build time: -ldflags "-X main.version=<git sha>".
var version = "dev"

type config struct {
	Port            string
	Installation    string
	SecretsDir      string
	RequiredSecrets []string
	DatabaseHost    string // empty: no database
	DatabaseName    string
	DatabaseUser    string // the installation identity's name in Entra ID
}

func loadConfig() config {
	return config{
		Port:            envOr("PORT", "8080"),
		Installation:    envOr("INSTALLATION", "unknown"),
		SecretsDir:      envOr("SECRETS_DIR", "/mnt/secrets-store"),
		RequiredSecrets: splitList(os.Getenv("REQUIRED_SECRETS")),
		DatabaseHost:    strings.TrimSpace(os.Getenv("DATABASE_HOST")),
		DatabaseName:    envOr("DATABASE_NAME", "legacyapp"),
		DatabaseUser:    strings.TrimSpace(os.Getenv("DATABASE_USER")),
	}
}

func envOr(key, fallback string) string {
	if value := strings.TrimSpace(os.Getenv(key)); value != "" {
		return value
	}
	return fallback
}

func splitList(value string) []string {
	var items []string
	for _, item := range strings.Split(value, ",") {
		if item = strings.TrimSpace(item); item != "" {
			items = append(items, item)
		}
	}
	return items
}

// secretFile describes a mounted secret without revealing it.
type secretFile struct {
	Name  string `json:"name"`
	Bytes int64  `json:"bytes"`
}

// listSecrets returns the secret files in dir. The CSI driver writes them as
// symbolic links into a hidden, atomically swapped folder, so hidden entries
// are skipped and links are followed.
func listSecrets(dir string) []secretFile {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return []secretFile{}
	}
	secrets := []secretFile{}
	for _, entry := range entries {
		if strings.HasPrefix(entry.Name(), ".") {
			continue
		}
		info, err := os.Stat(filepath.Join(dir, entry.Name()))
		if err != nil || info.IsDir() {
			continue
		}
		secrets = append(secrets, secretFile{Name: entry.Name(), Bytes: info.Size()})
	}
	sort.Slice(secrets, func(i, j int) bool { return secrets[i].Name < secrets[j].Name })
	return secrets
}

// missingSecrets returns the required secrets that are absent or empty.
func missingSecrets(cfg config) []string {
	present := map[string]bool{}
	for _, secret := range listSecrets(cfg.SecretsDir) {
		present[secret.Name] = secret.Bytes > 0
	}
	missing := []string{}
	for _, name := range cfg.RequiredSecrets {
		if !present[name] {
			missing = append(missing, name)
		}
	}
	return missing
}

// databaseCheck creates the schema once, then checks the connection. It logs
// the reason whenever the outcome changes, not on every probe.
type databaseCheck struct {
	db          *sql.DB
	schemaReady atomic.Bool
	mu          sync.Mutex
	lastResult  string
}

func (d *databaseCheck) ready(ctx context.Context) error {
	if d.db == nil {
		return nil
	}
	err := d.check(ctx)
	result := "ok"
	if err != nil {
		result = err.Error()
	}
	d.mu.Lock()
	defer d.mu.Unlock()
	if result != d.lastResult {
		if err != nil {
			slog.Warn("database not ready", "error", result)
		} else {
			slog.Info("database ready")
		}
		d.lastResult = result
	}
	return err
}

func (d *databaseCheck) check(ctx context.Context) error {
	if !d.schemaReady.Load() {
		if err := ensureSchema(ctx, d.db); err != nil {
			return err
		}
		d.schemaReady.Store(true)
	}
	return d.db.PingContext(ctx)
}

func newMux(cfg config, db *sql.DB) *http.ServeMux {
	hostname, _ := os.Hostname()
	database := &databaseCheck{db: db}
	mux := http.NewServeMux()

	mux.HandleFunc("GET /{$}", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{
			"app":          "legacy-app",
			"version":      version,
			"installation": cfg.Installation,
			"pod":          hostname,
			"secrets":      listSecrets(cfg.SecretsDir),
			"database":     cfg.DatabaseHost,
		})
	})

	// Liveness: the process answers. Never depends on anything outside it,
	// so a Key Vault problem can't make Kubernetes restart every pod.
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})

	// Readiness: the pod gets traffic only once its required secrets exist
	// and, if it has one, its database answers.
	mux.HandleFunc("GET /readyz", func(w http.ResponseWriter, r *http.Request) {
		if missing := missingSecrets(cfg); len(missing) > 0 {
			writeJSON(w, http.StatusServiceUnavailable, map[string]any{"status": "waiting", "missingSecrets": missing})
			return
		}
		ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
		defer cancel()
		if err := database.ready(ctx); err != nil {
			writeJSON(w, http.StatusServiceUnavailable, map[string]string{"status": "waiting", "database": "unreachable"})
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ready"})
	})

	mux.HandleFunc("GET /orders", ordersSummary(db))

	mux.HandleFunc("GET /version", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]string{"version": version})
	})

	return mux
}

func writeJSON(w http.ResponseWriter, status int, body any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(body)
}

// logRequests writes one JSON line per request, except probes.
func logRequests(logger *slog.Logger, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		next.ServeHTTP(w, r)
		if r.URL.Path == "/healthz" || r.URL.Path == "/readyz" {
			return
		}
		logger.Info("request", "method", r.Method, "path", r.URL.Path, "duration_ms", time.Since(start).Milliseconds())
	})
}

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	slog.SetDefault(logger)
	cfg := loadConfig()

	if len(os.Args) > 1 && os.Args[1] == "import" {
		os.Exit(runImport(cfg, os.Args[2:]))
	}

	var db *sql.DB
	if cfg.DatabaseHost != "" {
		tokens, err := workloadIdentityFromEnv(databaseScope)
		if err != nil {
			logger.Error("database configured, but no identity", "error", err)
			os.Exit(1)
		}
		db = openDatabase(cfg.DatabaseHost, cfg.DatabaseName, cfg.DatabaseUser, tokens)
		defer db.Close()
	}

	server := &http.Server{
		Addr:              ":" + cfg.Port,
		Handler:           logRequests(logger, newMux(cfg, db)),
		ReadHeaderTimeout: 5 * time.Second,
	}

	// Kubernetes sends SIGTERM before it stops a pod: finish open requests.
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, os.Interrupt)
	defer stop()

	go func() {
		logger.Info("starting", "version", version, "installation", cfg.Installation, "port", cfg.Port, "database", cfg.DatabaseHost)
		if err := server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			logger.Error("server stopped", "error", err)
			os.Exit(1)
		}
	}()

	<-ctx.Done()
	shutdown, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := server.Shutdown(shutdown); err != nil {
		logger.Error("shutdown", "error", err)
	}
	logger.Info("stopped")
}
