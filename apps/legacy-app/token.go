package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"os"
	"strings"
	"sync"
	"time"
)

// databaseScope is the Entra ID resource for Azure Database for PostgreSQL.
const databaseScope = "https://ossrdbms-aad.database.windows.net/.default"

// tokenProvider returns an Entra ID access token.
type tokenProvider interface {
	Token(ctx context.Context) (string, error)
}

// workloadIdentity exchanges the Kubernetes service account token, which the
// Workload ID webhook mounts into the pod, for an Entra ID access token of the
// installation's managed identity. No secret is involved at any step.
type workloadIdentity struct {
	clientID, tenantID, authorityHost, tokenFile, scope string
	httpClient                                          *http.Client

	mu      sync.Mutex
	token   string
	expires time.Time
}

// workloadIdentityFromEnv reads the variables the Workload ID webhook injects.
func workloadIdentityFromEnv(scope string) (*workloadIdentity, error) {
	w := &workloadIdentity{
		clientID:      os.Getenv("AZURE_CLIENT_ID"),
		tenantID:      os.Getenv("AZURE_TENANT_ID"),
		authorityHost: envOr("AZURE_AUTHORITY_HOST", "https://login.microsoftonline.com/"),
		tokenFile:     os.Getenv("AZURE_FEDERATED_TOKEN_FILE"),
		scope:         scope,
		httpClient:    &http.Client{Timeout: 15 * time.Second},
	}
	if w.clientID == "" || w.tenantID == "" || w.tokenFile == "" {
		return nil, errors.New("workload identity is not set up: AZURE_CLIENT_ID, AZURE_TENANT_ID and AZURE_FEDERATED_TOKEN_FILE are needed")
	}
	return w, nil
}

// Token returns a cached token, or a new one when less than five minutes of
// the cached one remain.
func (w *workloadIdentity) Token(ctx context.Context) (string, error) {
	w.mu.Lock()
	defer w.mu.Unlock()
	if w.token != "" && time.Until(w.expires) > 5*time.Minute {
		return w.token, nil
	}

	// Kubelet rotates this file, so it is read on every exchange.
	assertion, err := os.ReadFile(w.tokenFile)
	if err != nil {
		return "", fmt.Errorf("reading the service account token: %w", err)
	}
	form := url.Values{
		"client_id":             {w.clientID},
		"scope":                 {w.scope},
		"grant_type":            {"client_credentials"},
		"client_assertion_type": {"urn:ietf:params:oauth:client-assertion-type:jwt-bearer"},
		"client_assertion":      {strings.TrimSpace(string(assertion))},
	}
	endpoint := strings.TrimSuffix(w.authorityHost, "/") + "/" + w.tenantID + "/oauth2/v2.0/token"
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, strings.NewReader(form.Encode()))
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")

	resp, err := w.httpClient.Do(req)
	if err != nil {
		return "", fmt.Errorf("token request: %w", err)
	}
	defer resp.Body.Close()

	var body struct {
		AccessToken string `json:"access_token"`
		ExpiresIn   int    `json:"expires_in"`
		Error       string `json:"error"`
		Description string `json:"error_description"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&body); err != nil {
		return "", fmt.Errorf("token response (HTTP %d): %w", resp.StatusCode, err)
	}
	if resp.StatusCode != http.StatusOK || body.AccessToken == "" {
		return "", fmt.Errorf("token request refused (HTTP %d): %s: %s", resp.StatusCode, body.Error, body.Description)
	}
	w.token = body.AccessToken
	w.expires = time.Now().Add(time.Duration(body.ExpiresIn) * time.Second)
	return w.token, nil
}
