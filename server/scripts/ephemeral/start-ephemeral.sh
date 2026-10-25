#!/usr/bin/env bash
set -euo pipefail

APP_NAME="gotify"
BRANCH_NAME="main"
SOURCE_BRANCH=""
NAMESPACE=""
HOSTNAME=""
TTL_HOURS="48"
REPO_URL="git@github.com:sp1222/gaiadev-gitops.git"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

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
  --source-branch BRANCH  Git revision to deploy initially (default: value of --branch)
  --namespace NAMESPACE   Override the derived namespace
  --host HOSTNAME         Override the derived ingress hostname
  --ttl-hours HOURS       Expiry annotation lifetime (default: 48)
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
    --help|-h) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

case "$APP_NAME" in
  gotify|beszel|vaultwarden|uptime-kuma|calibre|homarr|seafile) ;;
  *)
    echo "This branch currently supports ephemeral deployments for gotify, beszel, vaultwarden, uptime-kuma, calibre, homarr, and seafile only." >&2
    exit 1
    ;;
esac

[[ "$TTL_HOURS" =~ ^[0-9]+$ ]] || { echo "TTL must be numeric" >&2; exit 1; }
RAW_BRANCH_NAME="$BRANCH_NAME"
SOURCE_BRANCH="${SOURCE_BRANCH:-$BRANCH_NAME}"
BRANCH_SUFFIX="$(normalize_name "$BRANCH_NAME")"
NAMESPACE="${NAMESPACE:-${APP_NAME}-ephemeral-${BRANCH_SUFFIX}}"
HOSTNAME="${HOSTNAME:-${APP_NAME}-ephemeral-${BRANCH_SUFFIX}.gaiadev}"
EPHEMERAL_APP_NAME="${APP_NAME}-ephemeral-${BRANCH_SUFFIX}"
EPHEMERAL_SECRETS_DIR="${EPHEMERAL_SECRETS_DIR:-$SCRIPT_DIR}"
SEALED_SECRET_FILE="${EPHEMERAL_SECRETS_DIR}/${APP_NAME}/${EPHEMERAL_APP_NAME}.yaml"

if [[ "$APP_NAME" == "homarr" || "$APP_NAME" == "seafile" ]]; then
  SECRET_PREPARATION_ARGS=(
    --app "$APP_NAME"
    --branch "$BRANCH_NAME"
    --namespace "$NAMESPACE"
  )
  if [[ -n "${KUBESEAL_CERT:-}" ]]; then
    SECRET_PREPARATION_ARGS+=(--cert "$KUBESEAL_CERT")
  fi
  "$SCRIPT_DIR/prepare-ephemeral-secret.sh" "${SECRET_PREPARATION_ARGS[@]}"
fi

CREATED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
EXPIRES_AT="$(date -u -d "+${TTL_HOURS} hours" +%Y-%m-%dT%H:%M:%SZ)"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT
MANIFEST="${TMPDIR}/${EPHEMERAL_APP_NAME}.yaml"

cat > "$MANIFEST" <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: ${EPHEMERAL_APP_NAME}
  namespace: argocd
  labels:
    app.kubernetes.io/managed-by: ephemeral
    app.kubernetes.io/name: ${APP_NAME}
    app.kubernetes.io/instance: ${EPHEMERAL_APP_NAME}
    gaiadev.io/environment: ephemeral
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
          - \$gitops/apps/${APP_NAME}/values-ephemeral.yaml
          - \$gitops/management/versions.yaml
        parameters:
          - name: app.name
            value: "${EPHEMERAL_APP_NAME}"
          - name: app.namespace
            value: "${NAMESPACE}"
          - name: ingress.name
            value: "${EPHEMERAL_APP_NAME}-ingress"
          - name: ingress.host
            value: "${HOSTNAME}"
          - name: storage.pvName
            value: "${EPHEMERAL_APP_NAME}-pv"
          - name: storage.claimName
            value: "${EPHEMERAL_APP_NAME}-pvc"
          - name: storage.dataPvName
            value: "${EPHEMERAL_APP_NAME}-data-pv"
          - name: storage.dataClaimName
            value: "${EPHEMERAL_APP_NAME:0:49}-data-pvc"
          - name: storage.mariadbPvName
            value: "${EPHEMERAL_APP_NAME}-mariadb-pv"
          - name: storage.mariadbClaimName
            value: "${EPHEMERAL_APP_NAME:0:49}-mariadb-pvc"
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

echo "Applying ${EPHEMERAL_APP_NAME} from source ${SOURCE_BRANCH}"
if [[ "$APP_NAME" == "homarr" || "$APP_NAME" == "seafile" ]]; then
  if [[ "$APP_NAME" == "homarr" ]]; then
    SECRET_RESOURCE_NAME="homarr-secret"
  else
    SECRET_RESOURCE_NAME="seafile-secrets"
  fi
  kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -
  kubectl label namespace "$NAMESPACE" gaiadev.io/environment=ephemeral --overwrite
  kubectl apply --namespace "$NAMESPACE" -f "$SEALED_SECRET_FILE"
  kubectl get sealedsecret "$SECRET_RESOURCE_NAME" --namespace "$NAMESPACE" >/dev/null
  SECRET_WAIT_DEADLINE=$((SECONDS + 300))
  if ! SECRET_RESOURCE="$(kubectl get secret "$SECRET_RESOURCE_NAME" --namespace "$NAMESPACE" --ignore-not-found -o name)"; then
    echo "Failed to check for Secret ${SECRET_RESOURCE_NAME} in namespace ${NAMESPACE}." >&2
    exit 1
  fi
  while [[ -z "$SECRET_RESOURCE" && "$SECONDS" -lt "$SECRET_WAIT_DEADLINE" ]]; do
    sleep 2
    if ! SECRET_RESOURCE="$(kubectl get secret "$SECRET_RESOURCE_NAME" --namespace "$NAMESPACE" --ignore-not-found -o name)"; then
      echo "Failed to check for Secret ${SECRET_RESOURCE_NAME} in namespace ${NAMESPACE}." >&2
      exit 1
    fi
  done
  if [[ -z "$SECRET_RESOURCE" ]]; then
    echo "Timed out waiting for Sealed Secrets to create Secret ${SECRET_RESOURCE_NAME} in namespace ${NAMESPACE}." >&2
    exit 1
  fi
fi
kubectl apply -f "$MANIFEST"
echo "Namespace: ${NAMESPACE}"
echo "Host: https://${HOSTNAME}"
echo "Expiry: ${EXPIRES_AT}"
echo "Baseline check: kubectl wait application/${EPHEMERAL_APP_NAME} -n argocd --for=jsonpath='{.status.health.status}'=Healthy --timeout=10m"
