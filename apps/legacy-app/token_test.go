package main

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
)

func newTestIdentity(t *testing.T, handler http.HandlerFunc) (*workloadIdentity, *atomic.Int32) {
	t.Helper()
	calls := &atomic.Int32{}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		calls.Add(1)
		handler(w, r)
	}))
	t.Cleanup(server.Close)
	tokenFile := filepath.Join(t.TempDir(), "azure-identity-token")
	if err := os.WriteFile(tokenFile, []byte("kubernetes-service-account-jwt\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	return &workloadIdentity{
		clientID: "client-123", tenantID: "tenant-456", authorityHost: server.URL + "/",
		tokenFile: tokenFile, scope: databaseScope, httpClient: server.Client(),
	}, calls
}

func TestTokenExchangeSendsTheServiceAccountTokenAsAssertion(t *testing.T) {
	identity, _ := newTestIdentity(t, func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/tenant-456/oauth2/v2.0/token" {
			t.Errorf("path = %s", r.URL.Path)
		}
		if err := r.ParseForm(); err != nil {
			t.Fatal(err)
		}
		want := map[string]string{
			"client_id":             "client-123",
			"scope":                 databaseScope,
			"grant_type":            "client_credentials",
			"client_assertion_type": "urn:ietf:params:oauth:client-assertion-type:jwt-bearer",
			"client_assertion":      "kubernetes-service-account-jwt",
		}
		for key, value := range want {
			if got := r.PostForm.Get(key); got != value {
				t.Errorf("%s = %q, want %q", key, got, value)
			}
		}
		_ = json.NewEncoder(w).Encode(map[string]any{"access_token": "entra-token", "expires_in": 3600})
	})
	token, err := identity.Token(context.Background())
	if err != nil || token != "entra-token" {
		t.Fatalf("Token() = %q, %v", token, err)
	}
}

func TestTokenIsCachedUntilCloseToExpiry(t *testing.T) {
	identity, calls := newTestIdentity(t, func(w http.ResponseWriter, r *http.Request) {
		_ = json.NewEncoder(w).Encode(map[string]any{"access_token": "entra-token", "expires_in": 3600})
	})
	for i := 0; i < 3; i++ {
		if _, err := identity.Token(context.Background()); err != nil {
			t.Fatal(err)
		}
	}
	if calls.Load() != 1 {
		t.Fatalf("token endpoint called %d times, want 1", calls.Load())
	}

	shortLived, calls := newTestIdentity(t, func(w http.ResponseWriter, r *http.Request) {
		_ = json.NewEncoder(w).Encode(map[string]any{"access_token": "short", "expires_in": 60})
	})
	_, _ = shortLived.Token(context.Background())
	_, _ = shortLived.Token(context.Background())
	if calls.Load() != 2 {
		t.Fatalf("a token with under five minutes left was reused (%d calls)", calls.Load())
	}
}

func TestTokenRefusalIsReported(t *testing.T) {
	identity, _ := newTestIdentity(t, func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusBadRequest)
		_ = json.NewEncoder(w).Encode(map[string]any{"error": "invalid_client", "error_description": "AADSTS700213: no matching federated identity record"})
	})
	_, err := identity.Token(context.Background())
	if err == nil || !strings.Contains(err.Error(), "AADSTS700213") {
		t.Fatalf("err = %v, want the Entra ID error", err)
	}
}

func TestWorkloadIdentityNeedsTheWebhookVariables(t *testing.T) {
	t.Setenv("AZURE_CLIENT_ID", "")
	t.Setenv("AZURE_TENANT_ID", "tenant")
	t.Setenv("AZURE_FEDERATED_TOKEN_FILE", "/var/run/secrets/azure/tokens/azure-identity-token")
	if _, err := workloadIdentityFromEnv(databaseScope); err == nil {
		t.Fatal("want an error without AZURE_CLIENT_ID")
	}
}
