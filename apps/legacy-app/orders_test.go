package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/lib/pq"
)

const sampleExport = `id,customer,status,amount_cents,created_at
1002,customer-a-00017,paid,2599,2025-03-01T10:15:00Z
1001,customer-a-00003,shipped,1000,2025-02-28T23:59:59Z
`

func TestChecksumIgnoresRowOrderButNotValues(t *testing.T) {
	a := order{ID: 1, Customer: "x", Status: "paid", AmountCents: 100, CreatedAt: time.Date(2025, 1, 1, 0, 0, 0, 0, time.UTC)}
	b := order{ID: 2, Customer: "y", Status: "new", AmountCents: 200, CreatedAt: time.Date(2025, 1, 2, 0, 0, 0, 0, time.UTC)}
	if checksum([]order{a, b}) != checksum([]order{b, a}) {
		t.Fatal("row order changed the checksum")
	}
	changed := b
	changed.AmountCents = 201
	if checksum([]order{a, b}) == checksum([]order{a, changed}) {
		t.Fatal("a changed amount kept the same checksum")
	}
	helsinki := a
	helsinki.CreatedAt = a.CreatedAt.In(time.FixedZone("EET", 2*3600))
	if checksum([]order{a}) != checksum([]order{helsinki}) {
		t.Fatal("the same instant in another time zone changed the checksum")
	}
}

func TestReadExport(t *testing.T) {
	rows, err := readExport(strings.NewReader(sampleExport))
	if err != nil {
		t.Fatal(err)
	}
	if len(rows) != 2 || rows[0].ID != 1002 || rows[0].AmountCents != 2599 || rows[1].Status != "shipped" {
		t.Fatalf("rows = %+v", rows)
	}
}

func TestReadExportRejectsBadInput(t *testing.T) {
	for name, input := range map[string]string{
		"wrong header": "id,name\n1,x\n",
		"bad amount":   "id,customer,status,amount_cents,created_at\n1,x,paid,ten,2025-01-01T00:00:00Z\n",
		"bad date":     "id,customer,status,amount_cents,created_at\n1,x,paid,10,yesterday\n",
		"missing cell": "id,customer,status,amount_cents,created_at\n1,x,paid,10\n",
	} {
		if _, err := readExport(strings.NewReader(input)); err == nil {
			t.Errorf("%s: want an error", name)
		}
	}
}

func TestConnectorVerifiesTheServerCertificate(t *testing.T) {
	db := openDatabase("psql-example.postgres.database.azure.com", "legacyapp", "id-example", staticToken("t"))
	defer db.Close()
	connector := &tokenConnector{host: "h", port: 5432, sslMode: pq.SSLModeVerifyFull}
	cfg := connector.config("token-value")
	if cfg.SSLMode != pq.SSLModeVerifyFull || cfg.SSLRootCert != "system" || cfg.Password != "token-value" {
		t.Fatalf("config = %+v", cfg)
	}
}

type staticToken string

func (s staticToken) Token(context.Context) (string, error) { return string(s), nil }

// testDatabase connects to a local PostgreSQL when PGTEST_PORT is set, for
// example by a developer or a CI service container; otherwise the test is
// skipped. Password sign-in stands in for the Entra ID token.
func testDatabase(t *testing.T) *sql.DB {
	t.Helper()
	port := os.Getenv("PGTEST_PORT")
	if port == "" {
		t.Skip("PGTEST_PORT not set: no local PostgreSQL")
	}
	n, _ := strconv.Atoi(port)
	db := sql.OpenDB(&tokenConnector{
		host: envOr("PGTEST_HOST", "127.0.0.1"), port: uint16(n), database: envOr("PGTEST_DATABASE", "legacyapp"),
		user: envOr("PGTEST_USER", "appuser"), sslMode: pq.SSLModeDisable, tokens: staticToken(os.Getenv("PGTEST_PASSWORD")),
	})
	t.Cleanup(func() { _, _ = db.Exec("DROP TABLE IF EXISTS orders"); db.Close() })
	return db
}

func writeExport(t *testing.T, rows int) string {
	t.Helper()
	var b strings.Builder
	b.WriteString(strings.Join(exportHeader, ",") + "\n")
	for i := 0; i < rows; i++ {
		fmt.Fprintf(&b, "%d,customer-a-%05d,%s,%d,%s\n", 100000+i, i%500, []string{"new", "paid", "shipped"}[i%3], 100+i, time.Date(2025, 1, 1, 0, 0, i, 0, time.UTC).Format(time.RFC3339))
	}
	path := filepath.Join(t.TempDir(), "orders.csv")
	if err := os.WriteFile(path, []byte(b.String()), 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestImportLoadsAndVerifiesAgainstPostgres(t *testing.T) {
	db := testDatabase(t)
	ctx := context.Background()

	report, err := importExport(ctx, db, writeExport(t, 3000))
	if err != nil {
		t.Fatal(err)
	}
	if !report.Match || report.SourceRows != 3000 || report.TargetRows != 3000 || report.SourceSHA256 != report.TargetSHA256 {
		t.Fatalf("report = %+v", report)
	}

	// A rehearsal can be repeated: the second run replaces, not appends.
	report, err = importExport(ctx, db, writeExport(t, 1200))
	if err != nil || !report.Match || report.TargetRows != 1200 {
		t.Fatalf("second run: %+v, %v", report, err)
	}

	// The app answers from the same table, and is ready.
	recorder := httptest.NewRecorder()
	newMux(config{SecretsDir: t.TempDir()}, db).ServeHTTP(recorder, httptest.NewRequest(http.MethodGet, "/orders", nil))
	var summary map[string]any
	_ = json.Unmarshal(recorder.Body.Bytes(), &summary)
	if recorder.Code != http.StatusOK || summary["orders"] != float64(1200) {
		t.Fatalf("/orders = %d %v", recorder.Code, summary)
	}
	recorder = httptest.NewRecorder()
	newMux(config{SecretsDir: t.TempDir()}, db).ServeHTTP(recorder, httptest.NewRequest(http.MethodGet, "/readyz", nil))
	if recorder.Code != http.StatusOK {
		t.Fatalf("/readyz = %d %s", recorder.Code, recorder.Body.String())
	}
}

func TestFailedLoadKeepsThePreviousData(t *testing.T) {
	db := testDatabase(t)
	ctx := context.Background()
	if _, err := importExport(ctx, db, writeExport(t, 10)); err != nil {
		t.Fatal(err)
	}
	duplicate := []order{
		{ID: 1, Customer: "a", Status: "new", AmountCents: 1, CreatedAt: time.Now()},
		{ID: 1, Customer: "b", Status: "new", AmountCents: 2, CreatedAt: time.Now()},
	}
	if err := loadOrders(ctx, db, duplicate); err == nil {
		t.Fatal("want a primary key error")
	}
	rows, err := readOrders(ctx, db)
	if err != nil || len(rows) != 10 {
		t.Fatalf("after a failed load: %d rows, %v; want the 10 from before", len(rows), err)
	}
}

func TestReadyzWaitsForTheDatabase(t *testing.T) {
	unreachable := sql.OpenDB(&tokenConnector{host: "127.0.0.1", port: 1, database: "x", user: "x", sslMode: pq.SSLModeDisable, tokens: staticToken("x")})
	defer unreachable.Close()
	recorder := httptest.NewRecorder()
	newMux(config{SecretsDir: t.TempDir()}, unreachable).ServeHTTP(recorder, httptest.NewRequest(http.MethodGet, "/readyz", nil))
	if recorder.Code != http.StatusServiceUnavailable || !strings.Contains(recorder.Body.String(), "unreachable") {
		t.Fatalf("/readyz with an unreachable database = %d %s", recorder.Code, recorder.Body.String())
	}
}
