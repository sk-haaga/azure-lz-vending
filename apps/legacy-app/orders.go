package main

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/csv"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"net/http"
	"os"
	"sort"
	"strconv"
	"strings"
	"time"
)

// order is one row of the legacy application's orders table.
type order struct {
	ID          int64
	Customer    string
	Status      string
	AmountCents int64
	CreatedAt   time.Time
}

// canonical is how a row is written for the checksum, the same on both sides.
func (o order) canonical() string {
	return fmt.Sprintf("%d|%s|%s|%d|%s\n", o.ID, o.Customer, o.Status, o.AmountCents, o.CreatedAt.UTC().Format(time.RFC3339))
}

// checksum is the SHA-256 of all rows in id order: equal checksums mean the
// same rows with the same values, whatever order they were read in.
func checksum(rows []order) string {
	sorted := append([]order(nil), rows...)
	sort.Slice(sorted, func(i, j int) bool { return sorted[i].ID < sorted[j].ID })
	hash := sha256.New()
	for _, row := range sorted {
		_, _ = io.WriteString(hash, row.canonical())
	}
	return hex.EncodeToString(hash.Sum(nil))
}

var exportHeader = []string{"id", "customer", "status", "amount_cents", "created_at"}

// readExport parses the old VM's export: CSV with a header line.
func readExport(r io.Reader) ([]order, error) {
	reader := csv.NewReader(r)
	reader.FieldsPerRecord = len(exportHeader)
	header, err := reader.Read()
	if err != nil {
		return nil, fmt.Errorf("reading the header: %w", err)
	}
	if strings.Join(header, ",") != strings.Join(exportHeader, ",") {
		return nil, fmt.Errorf("unexpected header %q, want %q", strings.Join(header, ","), strings.Join(exportHeader, ","))
	}
	var rows []order
	for line := 2; ; line++ {
		record, err := reader.Read()
		if errors.Is(err, io.EOF) {
			return rows, nil
		}
		if err != nil {
			return nil, fmt.Errorf("line %d: %w", line, err)
		}
		id, err1 := strconv.ParseInt(record[0], 10, 64)
		amount, err2 := strconv.ParseInt(record[3], 10, 64)
		created, err3 := time.Parse(time.RFC3339, record[4])
		if err := errors.Join(err1, err2, err3); err != nil {
			return nil, fmt.Errorf("line %d: %w", line, err)
		}
		rows = append(rows, order{ID: id, Customer: record[1], Status: record[2], AmountCents: amount, CreatedAt: created})
	}
}

// loadOrders replaces the table's contents with rows in one transaction, so
// a failed run leaves the previous data in place and a run can be repeated.
func loadOrders(ctx context.Context, db *sql.DB, rows []order) error {
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.ExecContext(ctx, "TRUNCATE orders"); err != nil {
		return err
	}
	stmt, err := tx.PrepareContext(ctx, "COPY orders (id, customer, status, amount_cents, created_at) FROM STDIN")
	if err != nil {
		return err
	}
	for _, row := range rows {
		if _, err := stmt.ExecContext(ctx, row.ID, row.Customer, row.Status, row.AmountCents, row.CreatedAt); err != nil {
			return err
		}
	}
	if _, err := stmt.ExecContext(ctx); err != nil { // flush the COPY stream
		return err
	}
	if err := stmt.Close(); err != nil {
		return err
	}
	return tx.Commit()
}

func readOrders(ctx context.Context, db *sql.DB) ([]order, error) {
	result, err := db.QueryContext(ctx, "SELECT id, customer, status, amount_cents, created_at FROM orders ORDER BY id")
	if err != nil {
		return nil, err
	}
	defer result.Close()
	var rows []order
	for result.Next() {
		var row order
		if err := result.Scan(&row.ID, &row.Customer, &row.Status, &row.AmountCents, &row.CreatedAt); err != nil {
			return nil, err
		}
		rows = append(rows, row)
	}
	return rows, result.Err()
}

// importReport is what a rehearsal or a cutover records.
type importReport struct {
	SourceRows     int     `json:"sourceRows"`
	TargetRows     int     `json:"targetRows"`
	SourceSHA256   string  `json:"sourceSha256"`
	TargetSHA256   string  `json:"targetSha256"`
	Match          bool    `json:"match"`
	ReadSeconds    float64 `json:"readSeconds"`
	LoadSeconds    float64 `json:"loadSeconds"`
	VerifySeconds  float64 `json:"verifySeconds"`
	RowsPerSecond  float64 `json:"loadRowsPerSecond"` // for estimating a real cutover
	TotalSeconds   float64 `json:"totalSeconds"`
	Installation   string  `json:"installation"`
	DatabaseServer string  `json:"databaseServer"`
}

// importExport loads an export file and verifies the result.
func importExport(ctx context.Context, db *sql.DB, path string) (importReport, error) {
	report := importReport{}
	start := time.Now()

	file, err := os.Open(path)
	if err != nil {
		return report, err
	}
	defer file.Close()
	source, err := readExport(file)
	if err != nil {
		return report, err
	}
	report.SourceRows, report.SourceSHA256 = len(source), checksum(source)
	report.ReadSeconds = time.Since(start).Seconds()

	if err := ensureSchema(ctx, db); err != nil {
		return report, fmt.Errorf("schema: %w", err)
	}
	loadStart := time.Now()
	if err := loadOrders(ctx, db, source); err != nil {
		return report, fmt.Errorf("load: %w", err)
	}
	report.LoadSeconds = time.Since(loadStart).Seconds()
	if report.LoadSeconds > 0 {
		report.RowsPerSecond = math.Round(float64(report.SourceRows) / report.LoadSeconds)
	}

	verifyStart := time.Now()
	target, err := readOrders(ctx, db)
	if err != nil {
		return report, fmt.Errorf("verify: %w", err)
	}
	report.TargetRows, report.TargetSHA256 = len(target), checksum(target)
	report.VerifySeconds = time.Since(verifyStart).Seconds()

	report.Match = report.SourceRows == report.TargetRows && report.SourceSHA256 == report.TargetSHA256
	report.TotalSeconds = time.Since(start).Seconds()
	return report, nil
}

// runImport is the "import" command: legacy-app import <export.csv>.
func runImport(cfg config, args []string) int {
	if len(args) != 1 {
		fmt.Fprintln(os.Stderr, "usage: legacy-app import <export.csv>")
		return 2
	}
	if cfg.DatabaseHost == "" {
		fmt.Fprintln(os.Stderr, "DATABASE_HOST is not set")
		return 2
	}
	tokens, err := workloadIdentityFromEnv(databaseScope)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 2
	}
	db := openDatabase(cfg.DatabaseHost, cfg.DatabaseName, cfg.DatabaseUser, tokens)
	defer db.Close()

	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Minute)
	defer cancel()
	report, err := importExport(ctx, db, args[0])
	report.Installation, report.DatabaseServer = cfg.Installation, cfg.DatabaseHost
	_ = json.NewEncoder(os.Stdout).Encode(report)
	if err != nil {
		fmt.Fprintln(os.Stderr, "import failed:", err)
		return 1
	}
	if !report.Match {
		fmt.Fprintln(os.Stderr, "import finished, but the data doesn't match the export")
		return 1
	}
	return 0
}

// ordersSummary answers GET /orders: what the installation holds.
func ordersSummary(db *sql.DB) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if db == nil {
			writeJSON(w, http.StatusNotFound, map[string]string{"error": "no database configured"})
			return
		}
		ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
		defer cancel()
		var count, total int64
		if err := db.QueryRowContext(ctx, "SELECT count(*), coalesce(sum(amount_cents), 0) FROM orders").Scan(&count, &total); err != nil {
			writeJSON(w, http.StatusServiceUnavailable, map[string]string{"error": "database unavailable"})
			return
		}
		byStatus := map[string]int64{}
		rows, err := db.QueryContext(ctx, "SELECT status, count(*) FROM orders GROUP BY status")
		if err == nil {
			defer rows.Close()
			for rows.Next() {
				var status string
				var n int64
				if rows.Scan(&status, &n) == nil {
					byStatus[status] = n
				}
			}
		}
		writeJSON(w, http.StatusOK, map[string]any{"orders": count, "totalCents": total, "byStatus": byStatus})
	}
}
