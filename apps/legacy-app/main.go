// legacy-app stands in for an application that each customer used to run on
// its own virtual machine. The migration keeps its contract with the outside
// world: settings come from the environment and secrets are files in a
// directory. On the VM an installer wrote those files; on AKS the Secrets
// Store CSI driver mounts them from the installation's Key Vault.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"sort"
	"strings"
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
}

func loadConfig() config {
	return config{
		Port:            envOr("PORT", "8080"),
		Installation:    envOr("INSTALLATION", "unknown"),
		SecretsDir:      envOr("SECRETS_DIR", "/mnt/secrets-store"),
		RequiredSecrets: splitList(os.Getenv("REQUIRED_SECRETS")),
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

func newMux(cfg config) *http.ServeMux {
	hostname, _ := os.Hostname()
	mux := http.NewServeMux()

	mux.HandleFunc("GET /{$}", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{
			"app":          "legacy-app",
			"version":      version,
			"installation": cfg.Installation,
			"pod":          hostname,
			"secrets":      listSecrets(cfg.SecretsDir),
		})
	})

	// Liveness: the process answers. Never depends on anything outside it,
	// so a Key Vault problem can't make Kubernetes restart every pod.
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})

	// Readiness: the pod gets traffic only once its required secrets exist.
	mux.HandleFunc("GET /readyz", func(w http.ResponseWriter, r *http.Request) {
		if missing := missingSecrets(cfg); len(missing) > 0 {
			writeJSON(w, http.StatusServiceUnavailable, map[string]any{"status": "waiting", "missingSecrets": missing})
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ready"})
	})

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
	cfg := loadConfig()

	server := &http.Server{
		Addr:              ":" + cfg.Port,
		Handler:           logRequests(logger, newMux(cfg)),
		ReadHeaderTimeout: 5 * time.Second,
	}

	// Kubernetes sends SIGTERM before it stops a pod: finish open requests.
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, os.Interrupt)
	defer stop()

	go func() {
		logger.Info("starting", "version", version, "installation", cfg.Installation, "port", cfg.Port)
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
