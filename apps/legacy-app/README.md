# legacy-app

The sample application for the AKS migration landing zone type. It stands in
for software that each customer used to run on its own virtual machine.

The migration keeps the application's contract with its surroundings:

| On the VM | On AKS |
| --- | --- |
| Settings in the environment of a systemd service | Environment variables from the Helm values |
| Secrets as files written by the installer | Files mounted from the installation's Key Vault by the Secrets Store CSI driver, signed in with Workload ID |
| One VM per customer | One namespace per customer installation, two replicas spread over the nodes |
| Patching the VM | Rebuilding the image; the scan blocks known fixable vulnerabilities |
| A local database with a password | The installation's own PostgreSQL server, signed in to with its managed identity; no password exists |

## Endpoints

| Path | Answer |
| --- | --- |
| `/` | App, version, installation, pod name and the mounted secrets: names and sizes, never values |
| `/healthz` | Liveness: always `ok` while the process runs |
| `/readyz` | Readiness: `503` until every required secret file exists and isn't empty |
| `/version` | The Git commit the image was built from |
| `/orders` | Order count, total and count per status, from the installation's database |

Settings: `PORT` (8080), `INSTALLATION`, `SECRETS_DIR` (`/mnt/secrets-store`),
`REQUIRED_SECRETS` (comma-separated), and for the database `DATABASE_HOST`,
`DATABASE_NAME` (`legacyapp`) and `DATABASE_USER`. With a database, readiness
also waits for it, and the app creates its table on first use.

## Database access without a password

`token.go` exchanges the service account token that the Workload ID webhook
mounts (`AZURE_FEDERATED_TOKEN_FILE`) for an Entra ID token of the
installation's managed identity, and `db.go` uses it as the PostgreSQL
password on every new connection. The connection checks the server's
certificate and host name. The PostgreSQL driver (`lib/pq`) is vendored, so
builds need no network.

## Moving data

`legacy-app import <export.csv>` loads the old VM's export in one transaction
(the table's contents are replaced, so it can be repeated), reads everything
back, and prints a report: rows and SHA-256 checksums of export and database,
timings and rows per second. It exits non-zero if they differ.
`scripts/migration-rehearsal.sh` runs it as a Job in the cluster; see
`docs/runbooks/customer-cutover.md`.

## Build and run locally

```bash
cd apps/legacy-app
go test ./...      # database tests run when PGTEST_PORT points to a PostgreSQL
docker build --build-arg VERSION=local -t legacy-app:local .
docker run --rm -p 8080:8080 -e INSTALLATION=local legacy-app:local
curl -s localhost:8080/
```

## Image pipeline

`.github/workflows/legacy-app.yml`:

1. **Every pull request and push:** unit tests and database tests against a
   PostgreSQL container, Helm lint, image build, Trivy
   image scan (fails on fixable HIGH or CRITICAL vulnerabilities), Trivy scan
   of the rendered chart (fails on HIGH or CRITICAL misconfigurations) and a
   CycloneDX SBOM kept as a run artifact.
2. **Push to `main` only:** the scanned image, not a rebuild, is pushed to the
   shared registry by the landing zone's own deployment identity
   (`id-lzv-legacy-dev-plc-deploy`, AcrPush), signed in through the GitHub
   environment `lz-legacy-dev`. The run summary shows the digest that
   installations deploy (ADR-0021).
3. **Then:** the pipeline opens a pull request that sets the new digest in
   `gitops/installations/customer-a/release.yaml`. Merging it deploys the
   image; Flux does the rest. This needs the repository setting that lets
   GitHub Actions create pull requests.

## Helm chart

`chart/` deploys one installation: service account with Workload ID,
SecretProviderClass for the installation's Key Vault, Deployment with the
restricted security context, Service (internal load balancer optional),
PodDisruptionBudget and NetworkPolicy. See `chart/values.yaml`; the
installation values live in `gitops/installations/<customer>/release.yaml`.
Flux picks up chart changes only when `version` in `Chart.yaml` changes, so
bump it with every chart change.
