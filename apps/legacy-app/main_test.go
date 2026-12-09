package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func get(t *testing.T, cfg config, path string) (int, map[string]any) {
	t.Helper()
	recorder := httptest.NewRecorder()
	newMux(cfg, nil).ServeHTTP(recorder, httptest.NewRequest(http.MethodGet, path, nil))
	body := map[string]any{}
	if err := json.Unmarshal(recorder.Body.Bytes(), &body); err != nil {
		t.Fatalf("%s: body is not JSON: %v", path, err)
	}
	return recorder.Code, body
}

func writeSecret(t *testing.T, dir, name, value string) {
	t.Helper()
	if err := os.WriteFile(filepath.Join(dir, name), []byte(value), 0o600); err != nil {
		t.Fatal(err)
	}
}

func TestHealthzIsAlwaysOK(t *testing.T) {
	cfg := config{SecretsDir: t.TempDir(), RequiredSecrets: []string{"db-password"}}
	if code, _ := get(t, cfg, "/healthz"); code != http.StatusOK {
		t.Fatalf("healthz = %d, want 200 even when secrets are missing", code)
	}
}

func TestReadyzWaitsForRequiredSecrets(t *testing.T) {
	dir := t.TempDir()
	cfg := config{SecretsDir: dir, RequiredSecrets: []string{"db-password"}}

	code, body := get(t, cfg, "/readyz")
	if code != http.StatusServiceUnavailable {
		t.Fatalf("readyz without the secret = %d, want 503", code)
	}
	if missing, _ := body["missingSecrets"].([]any); len(missing) != 1 || missing[0] != "db-password" {
		t.Fatalf("missingSecrets = %v, want [db-password]", body["missingSecrets"])
	}

	writeSecret(t, dir, "db-password", "s3cret")
	if code, _ := get(t, cfg, "/readyz"); code != http.StatusOK {
		t.Fatalf("readyz with the secret = %d, want 200", code)
	}
}

func TestEmptySecretDoesNotCountAsPresent(t *testing.T) {
	dir := t.TempDir()
	writeSecret(t, dir, "db-password", "")
	cfg := config{SecretsDir: dir, RequiredSecrets: []string{"db-password"}}
	if code, _ := get(t, cfg, "/readyz"); code != http.StatusServiceUnavailable {
		t.Fatalf("readyz with an empty secret = %d, want 503", code)
	}
}

func TestRootListsSecretNamesButNeverValues(t *testing.T) {
	dir := t.TempDir()
	writeSecret(t, dir, "db-password", "do-not-print-me")
	if err := os.Mkdir(filepath.Join(dir, "..data"), 0o700); err != nil {
		t.Fatal(err)
	}
	cfg := config{Installation: "customer-a", SecretsDir: dir}

	recorder := httptest.NewRecorder()
	newMux(cfg, nil).ServeHTTP(recorder, httptest.NewRequest(http.MethodGet, "/", nil))
	raw := recorder.Body.String()

	if strings.Contains(raw, "do-not-print-me") {
		t.Fatal("the response contains a secret value")
	}
	if !strings.Contains(raw, `"name":"db-password"`) || !strings.Contains(raw, `"bytes":15`) {
		t.Fatalf("the response should name the secret and its size: %s", raw)
	}
	if strings.Contains(raw, "..data") {
		t.Fatal("hidden CSI folders must not be listed")
	}
	if !strings.Contains(raw, `"installation":"customer-a"`) {
		t.Fatalf("installation missing: %s", raw)
	}
}

func TestMissingSecretsDirIsNotAnError(t *testing.T) {
	cfg := config{SecretsDir: filepath.Join(t.TempDir(), "absent")}
	code, body := get(t, cfg, "/")
	if code != http.StatusOK {
		t.Fatalf("root = %d, want 200", code)
	}
	if secrets, _ := body["secrets"].([]any); len(secrets) != 0 {
		t.Fatalf("secrets = %v, want an empty list", body["secrets"])
	}
}

func TestUnknownPathIs404(t *testing.T) {
	recorder := httptest.NewRecorder()
	newMux(config{SecretsDir: t.TempDir()}, nil).ServeHTTP(recorder, httptest.NewRequest(http.MethodGet, "/admin", nil))
	if recorder.Code != http.StatusNotFound {
		t.Fatalf("/admin = %d, want 404", recorder.Code)
	}
}

func TestSplitList(t *testing.T) {
	got := splitList(" db-password, ,api-key ")
	if len(got) != 2 || got[0] != "db-password" || got[1] != "api-key" {
		t.Fatalf("splitList = %v", got)
	}
}
