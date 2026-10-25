#!/usr/bin/env bash
set -euo pipefail

APP_NAME="homarr"
BRANCH_NAME=""
NAMESPACE=""
SECRET_FILE=""
CERT_FILE=""
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

normalize_name() {
  local value="${1:-}"
  value="$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9-]+/-/g; s/-+/-/g; s/^-+//; s/-+$//')"
  [[ -n "$value" ]] || value="main"
  printf '%s' "${value:0:40}"
}

usage() {
  cat <<'EOF'
Usage: prepare-ephemeral-secret.sh --branch BRANCH [--secret-file PATH] [--cert PATH]

Creates a namespace-bound Homarr SealedSecret from a server-local Kubernetes
Secret YAML file. The source must name the Secret "homarr-secret", use
"__EPHEMERAL_NAMESPACE__" as its namespace, and should be mode 600. By default,
the source is <script-dir>/<app>/<app>-secret.yaml and the Sealed Secrets
controller certificate is fetched from the current Kubernetes context.

Options:
  --app APP_NAME          App name (currently homarr only)
  --branch BRANCH         Branch used to derive the ephemeral namespace
  --namespace NAMESPACE   Namespace override, matching start-ephemeral.sh
  --secret-file PATH      Server-local Kubernetes Secret YAML file
  --cert PATH             Controller certificate (fetched from cluster if omitted)
  --help                  Show help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app) APP_NAME="$2"; shift 2 ;;
    --branch) BRANCH_NAME="$2"; shift 2 ;;
    --namespace) NAMESPACE="$2"; shift 2 ;;
    --secret-file) SECRET_FILE="$2"; shift 2 ;;
    --cert) CERT_FILE="$2"; shift 2 ;;
    --help|-h) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

[[ "$APP_NAME" == "homarr" ]] || { echo "Only homarr ephemeral secrets are supported currently." >&2; exit 1; }
[[ -n "$BRANCH_NAME" ]] || { echo "--branch is required" >&2; exit 1; }
SECRET_FILE="${SECRET_FILE:-${SCRIPT_DIR}/${APP_NAME}/${APP_NAME}-secret.yaml}"
[[ -f "$SECRET_FILE" ]] || { echo "Secret YAML file does not exist: ${SECRET_FILE}" >&2; exit 1; }
[[ -r "$SECRET_FILE" ]] || { echo "Secret YAML file is not readable: ${SECRET_FILE}" >&2; exit 1; }
if [[ -n "$CERT_FILE" && ! -f "$CERT_FILE" ]]; then
  echo "Certificate file does not exist: ${CERT_FILE}" >&2
  exit 1
fi
grep -Eq '^kind:[[:space:]]*Secret[[:space:]]*$' "$SECRET_FILE" || { echo "Secret YAML file must define kind: Secret." >&2; exit 1; }
grep -Eq '^  name:[[:space:]]*homarr-secret[[:space:]]*$' "$SECRET_FILE" || { echo "Secret YAML metadata.name must be homarr-secret." >&2; exit 1; }
grep -Eq '^  namespace:[[:space:]]*__EPHEMERAL_NAMESPACE__[[:space:]]*$' "$SECRET_FILE" || {
  echo "Secret YAML metadata.namespace must be __EPHEMERAL_NAMESPACE__." >&2
  exit 1
}
grep -Eq '^  SECRET_ENCRYPTION_KEY:' "$SECRET_FILE" || { echo "Secret YAML stringData must define SECRET_ENCRYPTION_KEY." >&2; exit 1; }

FILE_MODE="$(stat -c '%a' "$SECRET_FILE")"
if (( (8#$FILE_MODE & 077) != 0 )); then
  echo "Secret YAML file permissions are too broad; run chmod 600 on ${SECRET_FILE}." >&2
  exit 1
fi

BRANCH_SUFFIX="$(normalize_name "$BRANCH_NAME")"
APPLICATION_NAME="${APP_NAME}-ephemeral-${BRANCH_SUFFIX}"
NAMESPACE="${NAMESPACE:-$APPLICATION_NAME}"
[[ "$NAMESPACE" =~ ^[a-z0-9]([-a-z0-9]*[a-z0-9])?$ && ${#NAMESPACE} -le 63 ]] || {
  echo "Invalid Kubernetes namespace: ${NAMESPACE}" >&2
  exit 1
}
EPHEMERAL_SECRETS_DIR="${EPHEMERAL_SECRETS_DIR:-$SCRIPT_DIR}"
SECRET_DIR="${EPHEMERAL_SECRETS_DIR}/${APP_NAME}"
SEALED_SECRET_FILE="${SECRET_DIR}/${APPLICATION_NAME}.json"

install -d -m 700 "$SECRET_DIR"
umask 077
TEMP_FILE="$(mktemp "${SECRET_DIR}/.${APPLICATION_NAME}.XXXXXX")"
FETCHED_CERT=""
if [[ -z "$CERT_FILE" ]]; then
  FETCHED_CERT="$(mktemp "${SECRET_DIR}/.${APPLICATION_NAME}-cert.XXXXXX")"
  if ! kubeseal --fetch-cert > "$FETCHED_CERT"; then
    rm -f "$TEMP_FILE" "$FETCHED_CERT"
    echo "Could not fetch the Sealed Secrets public certificate from the current Kubernetes context." >&2
    exit 1
  fi
  CERT_FILE="$FETCHED_CERT"
fi
trap 'rm -f "$TEMP_FILE" ${FETCHED_CERT:+"$FETCHED_CERT"}' EXIT

sed "s/__EPHEMERAL_NAMESPACE__/${NAMESPACE}/g" "$SECRET_FILE" |
  kubeseal --scope strict --cert "$CERT_FILE" --format json > "$TEMP_FILE"

mv "$TEMP_FILE" "$SEALED_SECRET_FILE"
if [[ -n "$FETCHED_CERT" ]]; then
  rm -f "$FETCHED_CERT"
fi
trap - EXIT
echo "Prepared namespace-bound Homarr SealedSecret: ${SEALED_SECRET_FILE}"
