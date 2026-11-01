#!/usr/bin/env bash
set -euo pipefail

APP_NAME="gotify"
BRANCH_NAME=""
SOURCE_BRANCH=""
TIMEOUT="10m"

usage() {
  cat <<'EOF'
Usage: promote-ephemeral.sh --branch INSTANCE_BRANCH [options]

Promotes an existing ephemeral Application to a candidate Git revision.

Options:
  --app APP_NAME              App name (default: gotify)
  --branch INSTANCE_BRANCH    Branch label used to identify the ephemeral Application
  --source-branch GIT_REF     Candidate Git revision (default: value of --branch)
  --timeout DURATION          Health wait timeout (default: 10m)
  --help                      Show help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app) APP_NAME="$2"; shift 2 ;;
    --branch) BRANCH_NAME="$2"; shift 2 ;;
    --source-branch) SOURCE_BRANCH="$2"; shift 2 ;;
    --timeout) TIMEOUT="$2"; shift 2 ;;
    --help|-h) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

[[ -n "$BRANCH_NAME" ]] || { echo "--branch is required" >&2; exit 1; }
SOURCE_BRANCH="${SOURCE_BRANCH:-$BRANCH_NAME}"
case "$APP_NAME" in
  gotify|beszel|vaultwarden|uptime-kuma|calibre|homarr|seafile|immich) ;;
  *) echo "This branch currently supports ephemeral promotion for gotify, beszel, vaultwarden, uptime-kuma, calibre, homarr, seafile, and immich only." >&2; exit 1 ;;
esac
normalize_name() {
  local value="$1"
  value="$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9-]+/-/g; s/-+/-/g; s/^-+//; s/-+$//')"
  printf '%s' "${value:0:40}"
}

BRANCH_SUFFIX="$(normalize_name "$BRANCH_NAME")"
EPHEMERAL_APP_NAME="${APP_NAME}-ephemeral-${BRANCH_SUFFIX}"
echo "Waiting for ${EPHEMERAL_APP_NAME} baseline to become Healthy..."
kubectl wait application "$EPHEMERAL_APP_NAME" -n argocd --for=jsonpath='{.status.health.status}'=Healthy --timeout="$TIMEOUT"
kubectl patch application "$EPHEMERAL_APP_NAME" -n argocd --type=json \
  -p="[{\"op\":\"replace\",\"path\":\"/spec/sources/0/targetRevision\",\"value\":\"${SOURCE_BRANCH}\"},{\"op\":\"replace\",\"path\":\"/spec/sources/1/targetRevision\",\"value\":\"${SOURCE_BRANCH}\"},{\"op\":\"replace\",\"path\":\"/metadata/annotations/ephemeral.gaiadev.io~1phase\",\"value\":\"candidate\"}]"
echo "Promoted ${EPHEMERAL_APP_NAME} to ${SOURCE_BRANCH}."
