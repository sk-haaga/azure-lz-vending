package main

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"time"

	"github.com/lib/pq"
)

// tokenConnector opens PostgreSQL connections that sign in with an Entra ID
// token as the password. Tokens expire after about an hour, so every new
// connection asks for a current one; the pool retires connections early.
type tokenConnector struct {
	host, database, user string
	port                 uint16
	sslMode              pq.SSLMode
	tokens               tokenProvider
}

func (c *tokenConnector) config(token string) pq.Config {
	cfg := pq.Config{
		Host:            c.host,
		Port:            c.port,
		Database:        c.database,
		User:            c.user,
		Password:        token,
		SSLMode:         c.sslMode,
		ApplicationName: "legacy-app",
		ConnectTimeout:  10 * time.Second,
	}
	if c.sslMode == pq.SSLModeVerifyFull {
		cfg.SSLRootCert = "system"
	}
	return cfg
}

func (c *tokenConnector) Connect(ctx context.Context) (driver.Conn, error) {
	token, err := c.tokens.Token(ctx)
	if err != nil {
		return nil, err
	}
	connector, err := pq.NewConnectorConfig(c.config(token))
	if err != nil {
		return nil, err
	}
	return connector.Connect(ctx)
}

func (c *tokenConnector) Driver() driver.Driver { return &pq.Driver{} }

func openDatabase(host, database, user string, tokens tokenProvider) *sql.DB {
	db := sql.OpenDB(&tokenConnector{
		host: host, port: 5432, database: database, user: user, tokens: tokens,
		// Encrypted, and the server's certificate is checked against the
		// system's certificate authorities and its host name.
		sslMode: pq.SSLModeVerifyFull,
	})
	db.SetMaxOpenConns(4)
	db.SetMaxIdleConns(2)
	db.SetConnMaxLifetime(30 * time.Minute)
	return db
}

// schema is created by the app itself on first use; the import replaces the
// table's contents but never its structure.
const schema = `CREATE TABLE IF NOT EXISTS orders (
	id           bigint PRIMARY KEY,
	customer     text        NOT NULL,
	status       text        NOT NULL,
	amount_cents bigint      NOT NULL,
	created_at   timestamptz NOT NULL
)`

func ensureSchema(ctx context.Context, db *sql.DB) error {
	_, err := db.ExecContext(ctx, schema)
	return err
}
