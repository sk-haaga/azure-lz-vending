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

## Endpoints

| Path | Answer |
| --- | --- |
| `/` | App, version, installation, pod name and the mounted secrets: names and sizes, never values |
| `/healthz` | Liveness: always `ok` while the process runs |
| `/readyz` | Readiness: `503` until every required secret file exists and isn't empty |
| `/version` | The Git commit the image was built from |

Settings: `PORT` (8080), `INSTALLATION`, `SECRETS_DIR` (`/mnt/secrets-store`),
`REQUIRED_SECRETS` (comma-separated).

## Build and run locally

```bash
cd apps/legacy-app
go test ./...
docker build --build-arg VERSION=local -t legacy-app:local .
docker run --rm -p 8080:8080 -e INSTALLATION=local legacy-app:local
curl -s localhost:8080/
```

## Image pipeline

`.github/workflows/legacy-app.yml`:

1. **Every pull request and push:** unit tests, Helm lint, image build, Trivy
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
