#!/usr/bin/env bash
set -euo pipefail

APP_NAME=""
NAMESPACE=""
BRANCH_NAME="${GITHUB_HEAD_REF:-${GITHUB_REF_NAME:-manual}}"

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
Usage: teardown-ephemeral.sh --app gotify | --namespace gotify-ephemeral

Examples:
  ./scripts/ephemeral/teardown-ephemeral.sh --app gotify
  ./scripts/ephemeral/teardown-ephemeral.sh --namespace gotify-ephemeral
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
    --help|-h)
      usage; exit 0 ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1 ;;
  esac
done

BRANCH_NAME="$(normalize_name "$BRANCH_NAME")"

if [[ -n "$APP_NAME" && -z "$NAMESPACE" ]]; then
  NAMESPACE="${APP_NAME}-ephemeral"
  if [[ "$BRANCH_NAME" != "manual" ]]; then
    NAMESPACE="${NAMESPACE}-${BRANCH_NAME}"
  fi
fi

if [[ -z "$APP_NAME" && -n "$NAMESPACE" ]]; then
  APP_NAME="${NAMESPACE%-ephemeral}"
  if [[ "$NAMESPACE" == *"-ephemeral-"* ]]; then
    BRANCH_NAME="${NAMESPACE#*-ephemeral-}"
    BRANCH_NAME="$(normalize_name "$BRANCH_NAME")"
    APP_NAME="${NAMESPACE%-ephemeral-${BRANCH_NAME}}"
  fi

  if [[ -z "$APP_NAME" || "$APP_NAME" == "$NAMESPACE" ]]; then
    APP_NAME="${NAMESPACE%-ephemeral}"
  fi

  if [[ "$APP_NAME" == "$NAMESPACE" ]]; then
    APP_NAME="${NAMESPACE%-ephemeral}"
  fi
fi

if [[ -z "$APP_NAME" && -z "$NAMESPACE" ]]; then
  echo "Either --app or --namespace must be provided" >&2
  usage >&2
  exit 1
fi

TARGET_APP="${APP_NAME}-ephemeral"
TARGET_NAMESPACE="${NAMESPACE:-${APP_NAME}-ephemeral}"

kubectl delete application "${TARGET_APP}" -n argocd --ignore-not-found=true || true
kubectl delete namespace "${TARGET_NAMESPACE}" --ignore-not-found=true || true

# The shared NFS volume is intentionally left in place to support reuse across ephemeral runs
# for the same app. The PVC and app objects are the pieces that are short-lived.

echo "Ephemeral teardown requested for ${TARGET_APP} in ${TARGET_NAMESPACE}"
