#!/usr/bin/env bash
set -euo pipefail

APP_NAME="gotify"
BRANCH_NAME="main"
SOURCE_BRANCH=""
NAMESPACE=""
HOSTNAME=""
TTL_HOURS="48"
REPO_URL="git@github.com:sp1222/gaiadev-gitops.git"
STORAGE_SIZE="1Gi"
STORAGE_CLASS="nfs"
NFS_SERVER="192.168.0.99"

normalize_name() {
  local value="${1:-}"
  value="$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9-]+/-/g; s/-+/-/g; s/^-+//; s/-+$//')"
  [[ -n "$value" ]] || value="main"
  printf '%s' "${value:0:40}"
}

usage() {
  cat <<'EOF'
Usage: start-ephemeral.sh [options]

Creates an ArgoCD Application from a Git branch. Run this from a machine that
can reach the cluster through Tailscale.

Options:
  --app APP_NAME          App name (default: gotify)
  --branch BRANCH         Branch used to identify the ephemeral environment (default: main)
  --source-branch BRANCH  Git revision to deploy initially to promote from (default: value of --branch)
  --namespace NAMESPACE   Optional, override the derived namespace
  --host HOSTNAME         Optional, override the derived ingress hostname
  --ttl-hours HOURS       Optional, Expiry annotation lifetime (default: 48)
  --storage-size SIZE     Optional, PVC size (default: 1Gi)
  --storage-class CLASS   Optional, Storage class (default: nfs)
  --nfs-server IP         Optional, NFS server (default: 192.168.0.99)
  --help                  Show help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app) APP_NAME="$2"; shift 2 ;;
    --branch) BRANCH_NAME="$2"; shift 2 ;;
    --source-branch) SOURCE_BRANCH="$2"; shift 2 ;;
    --namespace) NAMESPACE="$2"; shift 2 ;;
    --host) HOSTNAME="$2"; shift 2 ;;
    --ttl-hours) TTL_HOURS="$2"; shift 2 ;;
    --storage-size) STORAGE_SIZE="$2"; shift 2 ;;
    --storage-class) STORAGE_CLASS="$2"; shift 2 ;;
    --nfs-server) NFS_SERVER="$2"; shift 2 ;;
    --help|-h) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

case "$APP_NAME" in
  gotify|beszel|calibre|uptime-kuma|vaultwarden) ;;
  *)
    echo "Ephemeral parameterization is not ready for ${APP_NAME}. Supported apps: gotify, beszel, calibre, uptime-kuma, vaultwarden." >&2
    echo "Homarr, Immich, Seafile, MCP, and Local-AI require dependency, secret, or node-storage isolation first." >&2
    exit 1
    ;;
esac

[[ "$TTL_HOURS" =~ ^[0-9]+$ ]] || { echo "TTL must be numeric" >&2; exit 1; }
RAW_BRANCH_NAME="$BRANCH_NAME"
SOURCE_BRANCH="${SOURCE_BRANCH:-$BRANCH_NAME}"
BRANCH_SUFFIX="$(normalize_name "$BRANCH_NAME")"
NAMESPACE="${NAMESPACE:-${APP_NAME}-ephemeral-${BRANCH_SUFFIX}}"
HOSTNAME="${HOSTNAME:-${APP_NAME}-ephemeral-${BRANCH_SUFFIX}.gaiadev}"
APPLICATION_NAME="${APP_NAME}-ephemeral-${BRANCH_SUFFIX}"
PV_NAME="${APPLICATION_NAME}-pv"
PVC_NAME="${APPLICATION_NAME}-pvc"

APP_STORAGE_PARAMETERS=""
if [[ "$APP_NAME" == "calibre" ]]; then
  APP_STORAGE_PARAMETERS="          - name: storage.library.pvName
            value: \"${APPLICATION_NAME}-library-pv\"
          - name: storage.library.claimName
            value: \"${APPLICATION_NAME}-library-pvc\"
          - name: storage.library.path
            value: \"/mnt/vol1/nfs/calibre-ephemeral/library\"
          - name: storage.config.pvName
            value: \"${APPLICATION_NAME}-config-pv\"
          - name: storage.config.claimName
            value: \"${APPLICATION_NAME}-config-pvc\"
          - name: storage.config.path
            value: \"/mnt/vol1/nfs/calibre-ephemeral/config\"
          - name: storage.ingest.pvName
            value: \"${APPLICATION_NAME}-ingest-pv\"
          - name: storage.ingest.claimName
            value: \"${APPLICATION_NAME}-ingest-pvc\"
          - name: storage.ingest.path
            value: \"/mnt/vol1/nfs/calibre-ephemeral/ingest\""
fi

CREATED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
EXPIRES_AT="$(date -u -d "+${TTL_HOURS} hours" +%Y-%m-%dT%H:%M:%SZ)"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT
MANIFEST="${TMPDIR}/${APPLICATION_NAME}.yaml"

cat > "$MANIFEST" <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: ${APPLICATION_NAME}
  namespace: argocd
  labels:
    app.kubernetes.io/managed-by: ephemeral
    ephemeral: "true"
    app: ${APP_NAME}
    branch: ${BRANCH_SUFFIX}
  annotations:
    ephemeral.gaiadev.io/created-at: "${CREATED_AT}"
    ephemeral.gaiadev.io/expires-at: "${EXPIRES_AT}"
    ephemeral.gaiadev.io/phase: "baseline"
    ephemeral.gaiadev.io/branch: "${RAW_BRANCH_NAME}"
spec:
  project: default
  sources:
    - repoURL: '${REPO_URL}'
      path: apps/${APP_NAME}
      targetRevision: "${SOURCE_BRANCH}"
      helm:
        valueFiles:
          - \$gitops/management/versions.yaml
        parameters:
          - name: app.name
            value: "${APPLICATION_NAME}"
          - name: app.namespace
            value: "${NAMESPACE}"
          - name: ingress.name
            value: "${APPLICATION_NAME}-ingress"
          - name: ingress.host
            value: "${HOSTNAME}"
          - name: storage.pvName
            value: "${PV_NAME}"
          - name: storage.claimName
            value: "${PVC_NAME}"
          - name: storage.size
            value: "${STORAGE_SIZE}"
          - name: storage.className
            value: "${STORAGE_CLASS}"
          - name: storage.nfs.server
            value: "${NFS_SERVER}"
          - name: storage.path
            value: "/mnt/vol1/nfs/${APP_NAME}-ephemeral"
          - name: storage.nfs.path
            value: "/mnt/vol1/nfs/${APP_NAME}-ephemeral"
${APP_STORAGE_PARAMETERS}
    - repoURL: '${REPO_URL}'
      targetRevision: "${SOURCE_BRANCH}"
      ref: gitops
  destination:
    server: 'https://kubernetes.default.svc'
    namespace: "${NAMESPACE}"
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
EOF

echo "Applying ${APPLICATION_NAME} from source ${SOURCE_BRANCH}"
kubectl apply -f "$MANIFEST"
echo "Namespace: ${NAMESPACE}"
echo "Host: https://${HOSTNAME}"
echo "Expiry: ${EXPIRES_AT}"
echo "Baseline check: kubectl wait application/${APPLICATION_NAME} -n argocd --for=jsonpath='{.status.health.status}'=Healthy --timeout=10m"
