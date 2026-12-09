# gitops

What runs inside the AKS migration clusters. Flux on each cluster pulls this
folder from `main`; no pipeline pushes to a cluster or holds its credentials
(ADR-0013).

```text
gitops/
  clusters/<landing zone>/      One folder per cluster: which installations it runs
  installations/<customer>/     One folder per customer installation
```

The vending pipeline creates the Flux configuration (`gitops`, in namespace
`cluster-config`) with one kustomization, `cluster`, pointing at
`./gitops/clusters/<landing zone>`.

Each installation folder holds its namespace, the platform values as a
ConfigMap, and a Flux `HelmRelease` (`release.yaml`) that installs
`apps/legacy-app/chart` from this repository with the customer's values.
HelmReleases live in `cluster-config`, next to the Git source, and deploy into
the customer's namespace (`targetNamespace`).

## Adding an installation

1. Add the installation to the landing zone request (`spec.aks.installations`)
   and merge: the pipeline creates its identity and Key Vault.
2. Put the installation's secrets into its Key Vault (`az keyvault secret set`).
3. Copy `installations/customer-a/` to `installations/<customer>/`, change the
   names and variables (`${customer_b_client_id}` and so on), add one line to
   the cluster's `kustomization.yaml`, and merge: Flux creates the namespace
   and installs the release.

## Deploying a new version

The image pipeline (`.github/workflows/legacy-app.yml`) pushes each scanned
image and opens a pull request that changes the digest in
`installations/customer-a/release.yaml`. Merging it is the deployment; Flux
upgrades the release within a few minutes and rolls back if the upgrade
fails. Rolling back by hand is a revert of that pull request.

Changes made by hand inside the cluster are reverted: the HelmRelease has
drift detection on, and the kustomization re-applies Git every two minutes.

## Platform values

Manifests use `${...}` variables for values that exist only after the
landing zone is built, such as `${customer_a_client_id}`; Flux fills them in
when it applies (see `modules/aks-workload/README.md`). A literal `$` in a
manifest must therefore be written as `$$`.

## Checking Flux

```bash
az k8s-configuration flux show -g rg-lzv-legacy-dev-plc -c aks-lzv-legacy-dev-plc -t managedClusters -n gitops \
  --query "{state:complianceState, kustomizations:kustomizations}"
```
