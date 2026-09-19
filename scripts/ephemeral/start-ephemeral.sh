#!/usr/bin/env bash
set -euo pipefail

APP_NAME="gotify"
NAMESPACE=""
HOSTNAME=""
BRANCH_NAME="${GITHUB_HEAD_REF:-${GITHUB_REF_NAME:-manual}}"
TTL_HOURS="48"
BASELINE_REVISION="HEAD"
CANDIDATE_IMAGE_TAG=""
STORAGE_SIZE="1Gi"
STORAGE_CLASS="nfs"
NFS_SERVER="192.168.0.99"
BASELINE_FIRST="true"

normalize_name() {
  local value="${1:-}"
  value="$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9-]+/-/g; s/-+/-/g; s/^-+//; s/-+$//')"
  if [[ -z "$value" ]]; then
    value="manual"
  fi
  if (( ${#value} > 30 )); then
    value="${value:0:30}"
    value="${value%-}"
  fi
  printf '%s' "$value"
}

usage() {
  cat <<'EOF'
Usage: start-ephemeral.sh --app gotify [options]

Options:
  --app APP_NAME                App name to deploy (default: gotify)
  --branch BRANCH_NAME          Branch or PR name to normalize into the deployment metadata (default: manual)
  --namespace NAMESPACE         Ephemeral namespace name (default: <app>-ephemeral[-<branch>])
  --host HOSTNAME               Ingress hostname (default: <app>-ephemeral.gaiadev)
  --ttl-hours HOURS             Expiry lifetime in hours (default: 48)
  --baseline-revision REV       Revision used for the stable baseline app (default: HEAD)
  --candidate-image-tag TAG     Optional candidate image tag to test after baseline validation
  --storage-size SIZE           Storage requested for the PVC (default: 1Gi)
  --storage-class CLASS         Storage class name (default: nfs)
  --nfs-server IP               NFS server IP (default: 192.168.0.99)
  --baseline-first BOOL         Validate the live baseline before candidate sync (default: true)
  --help                        Show help

Examples:
  ./scripts/ephemeral/start-ephemeral.sh --app gotify --namespace gotify-ephemeral --host gotify-ephemeral.gaiadev --ttl-hours 48
  ./scripts/ephemeral/start-ephemeral.sh --app gotify --candidate-image-tag 2.10.0
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app)
      APP_NAME="$2"; shift 2 ;;
    --branch)
      BRANCH_NAME="$2"; shift 2 ;;
    --namespace)
      NAMESPACE="$2"; shift 2 ;;
    --host)
      HOSTNAME="$2"; shift 2 ;;
    --ttl-hours)
      TTL_HOURS="$2"; shift 2 ;;
    --baseline-revision)
      BASELINE_REVISION="$2"; shift 2 ;;
    --candidate-image-tag)
      CANDIDATE_IMAGE_TAG="$2"; shift 2 ;;
    --storage-size)
      STORAGE_SIZE="$2"; shift 2 ;;
    --storage-class)
      STORAGE_CLASS="$2"; shift 2 ;;
    --nfs-server)
      NFS_SERVER="$2"; shift 2 ;;
    --baseline-first)
      BASELINE_FIRST="$2"; shift 2 ;;
    --help|-h)
      usage; exit 0 ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1 ;;
  esac
done

BRANCH_NAME="$(normalize_name "$BRANCH_NAME")"

if [[ -z "$NAMESPACE" ]]; then
  NAMESPACE="${APP_NAME}-ephemeral"
  if [[ "$BRANCH_NAME" != "manual" ]]; then
    NAMESPACE="${NAMESPACE}-${BRANCH_NAME}"
  fi
fi

if [[ -z "$HOSTNAME" ]]; then
  HOSTNAME="${APP_NAME}-ephemeral"
  if [[ "$BRANCH_NAME" != "manual" ]]; then
    HOSTNAME="${HOSTNAME}-${BRANCH_NAME}"
  fi
  HOSTNAME="${HOSTNAME}.gaiadev"
fi

if ! [[ "$TTL_HOURS" =~ ^[0-9]+$ ]]; then
  echo "TTL_HOURS must be a number of hours" >&2
  exit 1
fi

CREATED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
EXPIRES_AT="$(date -u -d "+${TTL_HOURS} hours" +%Y-%m-%dT%H:%M:%SZ)"

if [[ "$BASELINE_FIRST" == "true" ]]; then
  LIVE_STATUS="$(kubectl get application "${APP_NAME}" -n argocd -o jsonpath='{.status.health.status}' 2>/dev/null || true)"
  if [[ -z "$LIVE_STATUS" || "$LIVE_STATUS" != "Healthy" ]]; then
    echo "Baseline-first validation failed: live ${APP_NAME} app is not Healthy in ArgoCD."
    echo "Deploy the stable live app before attempting the ephemeral candidate sync."
    exit 1
  fi
fi

TMPDIR="$(mktemp -d)"
TMP_MANIFEST="${TMPDIR}/${APP_NAME}-ephemeral.yaml"

cat > "$TMP_MANIFEST" <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: ${APP_NAME}-ephemeral
  namespace: argocd
  labels:
    app.kubernetes.io/managed-by: ephemeral
    ephemeral: "true"
    app: ${APP_NAME}
    branch: ${BRANCH_NAME}
  annotations:
    ephemeral.gaiadev.io/created-at: "${CREATED_AT}"
    ephemeral.gaiadev.io/expires-at: "${EXPIRES_AT}"
    ephemeral.gaiadev.io/ttl-hours: "${TTL_HOURS}"
    ephemeral.gaiadev.io/baseline-first: "${BASELINE_FIRST}"
    ephemeral.gaiadev.io/branch: "${BRANCH_NAME}"
spec:
  project: default
  sources:
    - repoURL: 'git@github.com:sp1222/gaiadev-gitops.git'
      path: apps/${APP_NAME}
      targetRevision: "${BASELINE_REVISION}"
      helm:
        valueFiles:
          - $gitops/management/versions.yaml
        parameters:
          - name: app.name
            value: "${APP_NAME}-ephemeral"
          - name: app.namespace
            value: "${NAMESPACE}"
          - name: ingress.name
            value: "${APP_NAME}-ephemeral-ingress"
          - name: ingress.host
            value: "${HOSTNAME}"
          - name: storage.pvName
            value: "${APP_NAME}-ephemeral-pv"
          - name: storage.claimName
            value: "${APP_NAME}-ephemeral-pvc"
          - name: storage.size
            value: "${STORAGE_SIZE}"
          - name: storage.className
            value: "${STORAGE_CLASS}"
          - name: storage.nfs.server
            value: "${NFS_SERVER}"
          - name: storage.nfs.path
            value: "/mnt/vol1/nfs/${APP_NAME}-ephemeral"
          - name: app.baselineFirst
            value: "${BASELINE_FIRST}"
    - repoURL: 'git@github.com:sp1222/gaiadev-gitops.git'
      targetRevision: HEAD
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

if [[ -n "$CANDIDATE_IMAGE_TAG" ]]; then
  python3 - "$TMP_MANIFEST" "$CANDIDATE_IMAGE_TAG" <<'PY'
import sys, yaml
path, tag = sys.argv[1], sys.argv[2]
with open(path, 'r', encoding='utf-8') as fh:
    doc = yaml.safe_load(fh)

if not isinstance(doc, dict):
    raise SystemExit("Generated Application manifest was not a YAML dictionary")

spec = doc.get('spec', {})
for source in spec.get('sources', []):
    if source.get('path') == 'apps/gotify':
        params = source.setdefault('helm', {}).setdefault('parameters', [])
        has_tag = False
        for entry in params:
            if entry.get('name') == 'images.gotifyServer.tag':
                entry['value'] = tag
                has_tag = True
        if not has_tag:
            params.append({'name': 'images.gotifyServer.tag', 'value': tag})
        break

with open(path, 'w', encoding='utf-8') as fh:
    yaml.safe_dump(doc, fh, sort_keys=False)
PY
fi

echo "Applying ephemeral Application for ${APP_NAME} to namespace ${NAMESPACE}"
echo "Expiry: ${EXPIRES_AT}"

kubectl apply -f "$TMP_MANIFEST"

echo "Ephemeral app ready. Health and ingress checks can be performed with:"
echo "  kubectl get application ${APP_NAME}-ephemeral -n argocd"
echo "  kubectl get ingress -n ${NAMESPACE}"

echo "Baseline-first validation: ${BASELINE_FIRST}"
if [[ "$BASELINE_FIRST" == "true" ]]; then
  echo "Recommended order: deploy stable live app baseline first, then sync the candidate change against the ephemeral namespace."
fi
