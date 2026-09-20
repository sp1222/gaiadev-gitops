#!/usr/bin/env bash
set -euo pipefail

APP_NAME="gotify"
BRANCH_NAME=""
TIMEOUT="10m"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app) APP_NAME="$2"; shift 2 ;;
    --branch) BRANCH_NAME="$2"; shift 2 ;;
    --timeout) TIMEOUT="$2"; shift 2 ;;
    --help|-h) echo "Usage: promote-ephemeral.sh --branch BRANCH [--app gotify] [--timeout 10m]"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

[[ -n "$BRANCH_NAME" ]] || { echo "--branch is required" >&2; exit 1; }
case "$APP_NAME" in
  gotify|beszel|calibre|uptime-kuma|vaultwarden) ;;
  *) echo "Ephemeral promotion is not ready for ${APP_NAME}." >&2; exit 1 ;;
esac
normalize_name() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9-]+/-/g; s/-+/-/g; s/^-+//; s/-+$//'
}

BRANCH_SUFFIX="$(normalize_name "$BRANCH_NAME")"
APPLICATION_NAME="${APP_NAME}-ephemeral-${BRANCH_SUFFIX}"
echo "Waiting for ${APPLICATION_NAME} baseline to become Healthy..."
kubectl wait application "$APPLICATION_NAME" -n argocd --for=jsonpath='{.status.health.status}'=Healthy --timeout="$TIMEOUT"
kubectl patch application "$APPLICATION_NAME" -n argocd --type=json \
  -p="[{\"op\":\"replace\",\"path\":\"/spec/sources/0/targetRevision\",\"value\":\"${BRANCH_NAME}\"},{\"op\":\"replace\",\"path\":\"/spec/sources/1/targetRevision\",\"value\":\"${BRANCH_NAME}\"},{\"op\":\"replace\",\"path\":\"/metadata/annotations/ephemeral.gaiadev.io~1phase\",\"value\":\"candidate\"}]"
echo "Promoted ${APPLICATION_NAME} to ${BRANCH_NAME}."
