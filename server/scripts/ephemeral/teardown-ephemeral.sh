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
    gotify|beszel|vaultwarden|uptime-kuma|calibre|homarr) ;;
    *) echo "This branch currently supports ephemeral teardown for gotify, beszel, vaultwarden, uptime-kuma, calibre, and homarr only." >&2; exit 1 ;;
  esac
  BRANCH_SUFFIX="$(normalize_name "$BRANCH_NAME")"
  NAMESPACE="${NAMESPACE:-${APP_NAME}-ephemeral-${BRANCH_SUFFIX}}"
  APPLICATION_NAME="${APP_NAME}-ephemeral-${BRANCH_SUFFIX}"
else
  [[ -n "$NAMESPACE" ]] || { echo "--branch or --namespace is required" >&2; exit 1; }
  APPLICATION_NAME="$(kubectl get applications.argoproj.io -n argocd -l ephemeral=true -o jsonpath="{.items[?(@.spec.destination.namespace=='${NAMESPACE}')].metadata.name}" 2>/dev/null || true)"
  APP_NAME="${APPLICATION_NAME%-ephemeral-*}"
fi

[[ -n "$APPLICATION_NAME" ]] || { echo "No ephemeral Application found for ${NAMESPACE}" >&2; exit 1; }
case "$APP_NAME" in
  gotify|beszel|vaultwarden|uptime-kuma|calibre|homarr) ;;
  *) echo "This branch currently supports ephemeral teardown for gotify, beszel, vaultwarden, uptime-kuma, calibre, and homarr only." >&2; exit 1 ;;
esac
kubectl delete application "$APPLICATION_NAME" -n argocd --ignore-not-found=true
if [[ "$APP_NAME" == "homarr" ]]; then
  kubectl delete sealedsecret homarr-secret -n "$NAMESPACE" --ignore-not-found=true
fi
kubectl delete namespace "$NAMESPACE" --ignore-not-found=true
if [[ "$APP_NAME" == "calibre" ]]; then
  kubectl delete persistentvolume \
    "${APPLICATION_NAME}-library-pv" \
    "${APPLICATION_NAME}-config-pv" \
    "${APPLICATION_NAME}-ingest-pv" \
    --ignore-not-found=true
else
  kubectl delete persistentvolume "${APPLICATION_NAME}-pv" --ignore-not-found=true
fi
if [[ "$APP_NAME" == "homarr" ]]; then
  EPHEMERAL_SECRETS_DIR="${EPHEMERAL_SECRETS_DIR:-$SCRIPT_DIR}"
  rm -f "${EPHEMERAL_SECRETS_DIR}/homarr/${APPLICATION_NAME}.json"
fi
echo "Removed ${APPLICATION_NAME} and ${NAMESPACE}."
