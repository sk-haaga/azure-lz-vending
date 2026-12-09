#!/usr/bin/env bash
# Rehearses moving one installation's data from its old VM to its new
# PostgreSQL server, the way the cutover will do it:
#   1. export  a CSV, as the old VM's export job writes it (synthetic here)
#   2. move    it into the cluster, into the installation's namespace
#   3. import  with a Job that runs "legacy-app import" as the installation's
#              own identity: one transaction replaces the table's contents,
#              then the rows are read back and compared with the export
#   4. report  rows, checksums and timings; the time is the cutover estimate
# Rehearsals can be repeated: each run replaces the data.
#
# Usage: scripts/migration-rehearsal.sh customer-a [rows]   (rows: up to 15000)
set -euo pipefail

NS="${1:?installation, for example customer-a}"
ROWS="${2:-5000}"
[ "$ROWS" -ge 1 ] && [ "$ROWS" -le 15000 ] || { echo "rows must be 1-15000 (a ConfigMap holds at most 1 MiB)"; exit 2; }
awk 'BEGIN { exit !(strftime("%Y", 0, 1) == "1970") }' 2>/dev/null || { echo "needs an awk with strftime, such as GNU awk in Git Bash"; exit 2; }

JOB="migration-rehearsal-$(date +%Y%m%d%H%M%S)"
WORK="$(mktemp -d)"
cleanup() { rm -rf "$WORK"; kubectl delete configmap "$JOB-export" -n "$NS" --ignore-not-found >/dev/null; }
trap cleanup EXIT
started=$(date +%s)

# The app's own settings tell the Job which database and identity to use.
env_of() {
  kubectl get deployment legacy-app -n "$NS" \
    -o jsonpath="{.spec.template.spec.containers[0].env[?(@.name=='$1')].value}"
}
IMAGE="$(kubectl get deployment legacy-app -n "$NS" -o jsonpath='{.spec.template.spec.containers[0].image}')"
DB_HOST="$(env_of DATABASE_HOST)"
DB_NAME="$(env_of DATABASE_NAME)"
DB_USER="$(env_of DATABASE_USER)"
[ -n "$DB_HOST" ] || { echo "legacy-app in $NS has no database configured"; exit 1; }

echo "1/4 Export: $ROWS orders from the old VM (synthetic, same every run)"
awk -v rows="$ROWS" -v ns="$NS" 'BEGIN {
  srand(42); split("new,paid,shipped,delivered,cancelled", status, ",")
  print "id,customer,status,amount_cents,created_at"
  for (i = 1; i <= rows; i++) {
    t = 1704067200 + int(rand() * 60000000)
    printf "%d,%s-%05d,%s,%d,%s\n", 100000 + i, ns, int(rand() * 2000), status[1 + int(rand() * 5)],
      100 + int(rand() * 99900), strftime("%Y-%m-%dT%H:%M:%SZ", t, 1)
  }
}' > "$WORK/orders.csv"
echo "    $(wc -c < "$WORK/orders.csv") bytes, sha256 $(sha256sum "$WORK/orders.csv" | cut -c1-16)…"

echo "2/4 Move the export into namespace $NS"
export_file="$WORK/orders.csv"
# kubectl.exe on Windows can't read Git Bash paths such as /tmp/...
command -v cygpath >/dev/null 2>&1 && export_file="$(cygpath -w "$export_file")"
kubectl create configmap "$JOB-export" -n "$NS" --from-file=orders.csv="$export_file" >/dev/null

echo "3/4 Import with $IMAGE"
kubectl apply -f - >/dev/null <<YAML
apiVersion: batch/v1
kind: Job
metadata:
  name: $JOB
  namespace: $NS
  labels:
    app.kubernetes.io/name: legacy-app-migration
spec:
  backoffLimit: 0
  ttlSecondsAfterFinished: 3600
  template:
    metadata:
      labels:
        app.kubernetes.io/name: legacy-app-migration
        azure.workload.identity/use: "true"
    spec:
      serviceAccountName: legacy-app
      automountServiceAccountToken: false
      restartPolicy: Never
      securityContext:
        runAsNonRoot: true
        runAsUser: 65532
        runAsGroup: 65532
        seccompProfile:
          type: RuntimeDefault
      containers:
        - name: import
          image: $IMAGE
          args: ["import", "/export/orders.csv"]
          env:
            - { name: INSTALLATION, value: "$NS" }
            - { name: DATABASE_HOST, value: "$DB_HOST" }
            - { name: DATABASE_NAME, value: "$DB_NAME" }
            - { name: DATABASE_USER, value: "$DB_USER" }
          resources:
            requests: { cpu: 100m, memory: 128Mi }
            limits: { cpu: 500m, memory: 256Mi }
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            capabilities: { drop: ["ALL"] }
          volumeMounts:
            - { name: export, mountPath: /export, readOnly: true }
      volumes:
        - name: export
          configMap:
            name: $JOB-export
YAML

for _ in $(seq 1 120); do
  state="$(kubectl get job "$JOB" -n "$NS" -o jsonpath='{.status.succeeded}/{.status.failed}')"
  case "$state" in
    1/*) result=succeeded; break ;;
    */1) result=failed; break ;;
  esac
  sleep 5
done

echo "4/4 Report"
kubectl logs "job/$JOB" -n "$NS" | sed 's/,"/,\n  "/g; s/^{/{\n  /; s/}$/\n}/'
echo "    Job ${result:-timed out}; rehearsal took $(( $(date +%s) - started )) s end to end"
[ "${result:-}" = "succeeded" ]
