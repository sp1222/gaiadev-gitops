#!/usr/bin/env bash
set -euo pipefail

APP_NAME="gotify"
BRANCH_NAME=""
NAMESPACE=""
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

normalize_name() {
  local value="$1"
  value="$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9-]+/-/g; s/-+/-/g; s/^-+//; s/-+$//')"
  printf '%s' "${value:0:40}"
}

usage() {
  cat <<'EOF'
Usage: teardown-ephemeral.sh --branch BRANCH [options]

Options:
  --app APP_NAME        App name (default: gotify)
  --branch BRANCH       Branch used to derive the ephemeral name
  --namespace NAMESPACE Explicit namespace instead of branch derivation
  --help                Show help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app) APP_NAME="$2"; shift 2 ;;
    --branch) BRANCH_NAME="$2"; shift 2 ;;
    --namespace) NAMESPACE="$2"; shift 2 ;;
    --help|-h) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

if [[ -n "$BRANCH_NAME" ]]; then
  case "$APP_NAME" in
    gotify|beszel|vaultwarden|uptime-kuma|calibre|homarr|seafile) ;;
    *) echo "This branch currently supports ephemeral teardown for gotify, beszel, vaultwarden, uptime-kuma, calibre, homarr, and seafile only." >&2; exit 1 ;;
  esac
  BRANCH_SUFFIX="$(normalize_name "$BRANCH_NAME")"
  NAMESPACE="${NAMESPACE:-${APP_NAME}-ephemeral-${BRANCH_SUFFIX}}"
  EPHEMERAL_APP_NAME="${APP_NAME}-ephemeral-${BRANCH_SUFFIX}"
else
  [[ -n "$NAMESPACE" ]] || { echo "--branch or --namespace is required" >&2; exit 1; }
  EPHEMERAL_APP_NAME="$(kubectl get applications.argoproj.io -n argocd -l ephemeral=true -o jsonpath="{.items[?(@.spec.destination.namespace=='${NAMESPACE}')].metadata.name}" 2>/dev/null || true)"
  APP_NAME="${EPHEMERAL_APP_NAME%-ephemeral-*}"
fi

[[ -n "$EPHEMERAL_APP_NAME" ]] || { echo "No ephemeral Application found for ${NAMESPACE}" >&2; exit 1; }
case "$APP_NAME" in
  gotify|beszel|vaultwarden|uptime-kuma|calibre|homarr|seafile) ;;
  *) echo "This branch currently supports ephemeral teardown for gotify, beszel, vaultwarden, uptime-kuma, calibre, homarr, and seafile only." >&2; exit 1 ;;
esac
kubectl delete application "$EPHEMERAL_APP_NAME" -n argocd --ignore-not-found=true
if [[ "$APP_NAME" == "homarr" || "$APP_NAME" == "seafile" ]]; then
  if [[ "$APP_NAME" == "homarr" ]]; then
    SECRET_RESOURCE_NAME="homarr-secret"
  else
    SECRET_RESOURCE_NAME="seafile-secrets"
  fi
  kubectl delete sealedsecret "$SECRET_RESOURCE_NAME" -n "$NAMESPACE" --ignore-not-found=true
fi
kubectl delete namespace "$NAMESPACE" --ignore-not-found=true
if [[ "$APP_NAME" == "calibre" ]]; then
  kubectl delete persistentvolume \
    "${EPHEMERAL_APP_NAME}-library-pv" \
    "${EPHEMERAL_APP_NAME}-config-pv" \
    "${EPHEMERAL_APP_NAME}-ingest-pv" \
    --ignore-not-found=true
elif [[ "$APP_NAME" == "seafile" ]]; then
  kubectl delete persistentvolume \
    "${EPHEMERAL_APP_NAME}-data-pv" \
    "${EPHEMERAL_APP_NAME}-mariadb-pv" \
    --ignore-not-found=true
else
  kubectl delete persistentvolume "${EPHEMERAL_APP_NAME}-pv" --ignore-not-found=true
fi
if [[ "$APP_NAME" == "homarr" || "$APP_NAME" == "seafile" ]]; then
  EPHEMERAL_SECRETS_DIR="${EPHEMERAL_SECRETS_DIR:-$SCRIPT_DIR}"
  rm -f "${EPHEMERAL_SECRETS_DIR}/${APP_NAME}/${EPHEMERAL_APP_NAME}.yaml"
fi
echo "Removed ${EPHEMERAL_APP_NAME} and ${NAMESPACE}."
