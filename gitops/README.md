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

## Adding an installation

1. Add the installation to the landing zone request (`spec.aks.installations`)
   and merge: the pipeline creates its identity and Key Vault.
2. Add `installations/<customer>/` and one line in the cluster's
   `kustomization.yaml`, and merge: Flux creates the namespace and deploys it.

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
