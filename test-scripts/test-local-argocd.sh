#!/bin/bash

# Local ArgoCD Testing Script
# Tests Helm rendering and ArgoCD Application sync locally
# Requires: docker, kubectl, helm

set -e

echo "======================================"
echo "Local ArgoCD Testing Setup"
echo "======================================"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# How long to wait for ArgoCD apps to reach a terminal state (seconds)
APP_SYNC_TIMEOUT="${APP_SYNC_TIMEOUT:-180}"

# Check prerequisites
check_prerequisites() {
    echo -e "\n${YELLOW}Checking prerequisites...${NC}"

    for cmd in docker kubectl helm; do
        if ! command -v "$cmd" &> /dev/null; then
            echo -e "${RED}❌ $cmd is not installed${NC}"
            exit 1
        fi
        echo -e "${GREEN}✓ $cmd${NC}"
    done
}

install_argocd_cli() {
    echo -e "\n${YELLOW}Installing ArgoCD CLI...${NC}"

    if command -v argocd &> /dev/null; then
        echo -e "${GREEN}✓ argocd CLI already present${NC}"
        return
    fi

    # Pull the version that matches what we're installing via Helm so the CLI
    # and server speak the same API version.
    local version
    version=$(helm show chart argocd/argo-cd 2>/dev/null | grep '^appVersion:' | awk '{print $2}')
    version="${version:-latest}"

    local os
    os=$(uname -s | tr '[:upper:]' '[:lower:]')
    local arch
    arch=$(uname -m)
    [ "$arch" = "x86_64" ] && arch="amd64"

    local url="https://github.com/argoproj/argo-cd/releases/${version}/download/argocd-${os}-${arch}"
    [ "$version" = "latest" ] && url="https://github.com/argoproj/argo-cd/releases/latest/download/argocd-${os}-${arch}"

    curl -sSL "$url" -o /usr/local/bin/argocd
    chmod +x /usr/local/bin/argocd

    echo -e "${GREEN}✓ argocd CLI installed (${version})${NC}"
}

# Full k3s + ArgoCD setup
setup_kind_cluster() {
    echo -e "\n${YELLOW}Setting up local k3s cluster...${NC}\n"

    if docker ps | grep -q "k3s-test"; then
        echo "k3s container already running"
    else
        echo "Starting k3s in Docker..."
        docker run -d --name k3s-test \
            -p 6443:6443 \
            -p 80:80 \
            -p 443:443 \
            -e K3S_KUBECONFIG_MODE=644 \
            -e K3S_KUBECONFIG_OUTPUT=/output/kubeconfig.yaml \
            -v /tmp/k3s:/output \
            --privileged \
            rancher/k3s:latest \
            server --disable=traefik

        echo -n "Waiting for k3s to write kubeconfig"
        local waited=0
        until docker exec k3s-test test -f /output/kubeconfig.yaml 2>/dev/null; do
            sleep 2
            waited=$((waited + 2))
            echo -n "."
            if [ "$waited" -ge 60 ]; then
                echo -e "\n${RED}❌ Timed out waiting for k3s kubeconfig${NC}"
                exit 1
            fi
        done
        echo ""

        echo -e "${GREEN}✓ k3s cluster started${NC}"
    fi

    mkdir -p ~/.kube
    docker cp k3s-test:/output/kubeconfig.yaml ~/.kube/k3s-config.yaml
    chmod 600 ~/.kube/k3s-config.yaml
    export KUBECONFIG=~/.kube/k3s-config.yaml
    sed -i "s/0.0.0.0/127.0.0.1/g" ~/.kube/k3s-config.yaml

    echo -n "Waiting for kube-apiserver to be ready"
    local waited=0
    until kubectl cluster-info &>/dev/null; do
        sleep 2
        waited=$((waited + 2))
        echo -n "."
        if [ "$waited" -ge 60 ]; then
            echo -e "\n${RED}❌ Timed out waiting for kube-apiserver${NC}"
            exit 1
        fi
    done
    echo ""

    echo -e "${GREEN}✓ k3s cluster ready${NC}"
}

install_argocd() {
    echo -e "\n${YELLOW}Installing ArgoCD...${NC}\n"

    export KUBECONFIG=~/.kube/k3s-config.yaml

    kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -

    helm repo add argocd https://argoproj.github.io/argo-helm
    helm repo update

    helm upgrade --install argocd argocd/argo-cd \
        -n argocd \
        --set server.insecure=true \
        --wait \
        --timeout 5m

    # --wait ensures pods are Running, but the argocd-server gRPC/HTTP listener
    # can still be a few seconds behind the readiness probe passing.
    # Port-forward to a stable local address; log to a file so we can diagnose
    # failures and detect when the tunnel is actually bound.
    local pf_log="/tmp/argocd-port-forward.log"
    kubectl port-forward svc/argocd-server -n argocd 8080:80 >"$pf_log" 2>&1 &
    local pf_pid=$!

    # Step 1: wait for kubectl to confirm the tunnel is bound.
    # kubectl prints "Forwarding from 127.0.0.1:8080 -> ..." once it's ready.
    echo -n "Waiting for port-forward to bind"
    local waited=0
    until grep -q "Forwarding from" "$pf_log" 2>/dev/null; do
        # Check the background process is still alive — if it died the grep
        # will never match and we'd spin until timeout.
        if ! kill -0 "$pf_pid" 2>/dev/null; then
            echo -e "\n${RED}❌ kubectl port-forward exited unexpectedly${NC}"
            echo "--- port-forward log ---"
            cat "$pf_log"
            echo "--- argocd-server pod status ---"
            kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-server
            exit 1
        fi
        sleep 1
        waited=$((waited + 1))
        echo -n "."
        if [ "$waited" -ge 30 ]; then
            echo -e "\n${RED}❌ Timed out waiting for port-forward to bind${NC}"
            echo "--- port-forward log ---"
            cat "$pf_log"
            kill "$pf_pid" 2>/dev/null || true
            exit 1
        fi
    done
    echo ""

    # Step 2: poll /healthz until the HTTP server is actually serving.
    echo -n "Waiting for argocd-server /healthz"
    waited=0
    until curl -sf http://127.0.0.1:8080/healthz &>/dev/null; do
        if ! kill -0 "$pf_pid" 2>/dev/null; then
            echo -e "\n${RED}❌ kubectl port-forward died while waiting for /healthz${NC}"
            cat "$pf_log"
            exit 1
        fi
        sleep 2
        waited=$((waited + 2))
        echo -n "."
        if [ "$waited" -ge 60 ]; then
            echo -e "\n${RED}❌ Timed out waiting for argocd-server /healthz${NC}"
            echo "--- port-forward log ---"
            cat "$pf_log"
            echo "--- argocd-server pod logs (last 30 lines) ---"
            kubectl logs -n argocd -l app.kubernetes.io/name=argocd-server --tail=30 2>/dev/null || true
            kill "$pf_pid" 2>/dev/null || true
            exit 1
        fi
    done
    echo ""

    # Log in to the local ArgoCD server so the CLI works without extra flags.
    # The initial admin password is stored in a secret by ArgoCD.
    local password
    password=$(kubectl -n argocd get secret argocd-initial-admin-secret \
        -o jsonpath="{.data.password}" | base64 -d)

    argocd login 127.0.0.1:8080 \
        --username admin \
        --password "$password" \
        --plaintext \
        --insecure

    echo -e "${GREEN}✓ ArgoCD installed and CLI logged in${NC}"
}

# Discover Helm chart directories under apps/
discover_services() {
    local services=()
    local skip=("cert-manager" "kube-system" "traefik" "variables")

    for dir in apps/*/; do
        if [ -f "${dir}Chart.yaml" ]; then
            local service
            service=$(basename "$dir")
            local skip_it=false
            for s in "${skip[@]}"; do
                [ "$service" = "$s" ] && skip_it=true && break
            done
            $skip_it || services+=("$service")
        fi
    done

    echo "${services[@]}"
}

test_helm_rendering() {
    echo -e "\n${YELLOW}Testing Helm template rendering...${NC}\n"

    local failed=0
    local services
    read -ra services <<< "$(discover_services)"

    for service in "${services[@]}"; do
        echo -e "${YELLOW}Testing: $service${NC}"

        local out="/tmp/${service}-rendered.yaml"

        if ! helm template "$service" "apps/$service" \
                --values management/versions.yaml \
                --values "apps/${service}/values.yaml" \
                > "$out" 2>&1; then
            echo -e "  ${RED}❌ helm template failed for $service${NC}"
            cat "$out"
            failed=1
            continue
        fi

        local images
        images=$(grep -o "image: [^ ]*" "$out" | sort -u)
        echo -e "  ${GREEN}Images:${NC}"
        echo "$images" | sed 's/^/    /'
        echo ""
    done

    if [ "$failed" -ne 0 ]; then
        echo -e "${RED}❌ One or more Helm renders failed — aborting${NC}"
        exit 1
    fi

    echo -e "${GREEN}✓ All Helm renders succeeded${NC}"
}

create_applications() {
    echo -e "\n${YELLOW}Creating ArgoCD Applications...${NC}\n"

    export KUBECONFIG=~/.kube/k3s-config.yaml

    local target_revision="${GIT_BRANCH}"
    if [ -z "$target_revision" ] || [ "$target_revision" = "HEAD" ]; then
        echo -e "${RED}❌ GIT_BRANCH is not set or resolved to HEAD.${NC}"
        echo -e "${RED}   Ensure GIT_BRANCH is exported before calling this script.${NC}"
        exit 1
    fi
    echo -e "${YELLOW}Using targetRevision: $target_revision${NC}"

    local services
    read -ra services <<< "$(discover_services)"

    for service in "${services[@]}"; do
        kubectl apply -f - <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: ${service}-test
  namespace: argocd
spec:
  project: default
  sources:
    - repoURL: git@github.com:sp1222/gaiadev-gitops.git
      path: apps/${service}
      targetRevision: ${target_revision}
      helm:
        valueFiles:
          - \$gitops/management/versions.yaml
          - values.yaml
    - repoURL: git@github.com:sp1222/gaiadev-gitops.git
      targetRevision: ${target_revision}
      ref: gitops
  destination:
    server: https://kubernetes.default.svc
    namespace: ${service}
  syncPolicy:
    automated:
      prune: false
      selfHeal: false
    syncOptions:
      - CreateNamespace=true
EOF
        echo "Created Application: ${service}-test"
    done

    echo -e "${GREEN}✓ Applications created${NC}"
}

# Wait for every ArgoCD Application to leave the "Unknown" / "Progressing" sync
# state, then assert that none ended up in an error state.
#
# Terminal sync statuses : Synced | OutOfSync (not an error by itself)
# Terminal health statuses: Healthy | Degraded | Missing
#
# We fail the build if:
#   - sync status  == Unknown  (ArgoCD couldn't even reach the repo/render)
#   - health status == Degraded | Missing
#   - we time out before reaching a terminal state
verify_manifests() {
    echo -e "\n${YELLOW}Verifying ArgoCD Application states...${NC}\n"

    export KUBECONFIG=~/.kube/k3s-config.yaml

    local services
    read -ra services <<< "$(discover_services)"

    local overall_failed=0

    for service in "${services[@]}"; do
        local app="${service}-test"
        echo -e "${YELLOW}Waiting for: $app${NC}"

        local waited=0
        local sync_status=""
        local health_status=""

        # Poll until the app leaves transitional states or we time out
        while true; do
            sync_status=$(argocd app get "$app" \
                --output json 2>/dev/null \
                | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['status']['sync']['status'])" \
                2>/dev/null || echo "Unknown")

            health_status=$(argocd app get "$app" \
                --output json 2>/dev/null \
                | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['status']['health']['status'])" \
                2>/dev/null || echo "Unknown")

            # Leave the loop once we're out of transitional states
            if [[ "$sync_status" != "Unknown" && "$health_status" != "Progressing" ]]; then
                break
            fi

            if [ "$waited" -ge "$APP_SYNC_TIMEOUT" ]; then
                echo -e "  ${RED}❌ Timed out after ${APP_SYNC_TIMEOUT}s — sync: $sync_status  health: $health_status${NC}"
                overall_failed=1
                break
            fi

            sleep 5
            waited=$((waited + 5))
            echo -n "  [$waited/${APP_SYNC_TIMEOUT}s] sync=$sync_status health=$health_status"$'\r'
        done

        echo ""  # newline after the progress line

        # --- Assert on terminal state ---
        local app_failed=0

        if [ "$sync_status" = "Unknown" ]; then
            echo -e "  ${RED}❌ Sync status is Unknown — ArgoCD could not render or reach the manifests${NC}"
            app_failed=1
        fi

        if [[ "$health_status" = "Degraded" || "$health_status" = "Missing" ]]; then
            echo -e "  ${RED}❌ Health status is $health_status${NC}"
            app_failed=1
        fi

        if [ "$app_failed" -eq 0 ]; then
            echo -e "  ${GREEN}✓ $app — sync: $sync_status  health: $health_status${NC}"
        else
            # Dump ArgoCD conditions to help debug failures in CI
            echo -e "  ${YELLOW}--- ArgoCD conditions for $app ---${NC}"
            argocd app get "$app" 2>/dev/null || kubectl describe application "$app" -n argocd 2>/dev/null || true
            overall_failed=1
        fi
    done

    if [ "$overall_failed" -ne 0 ]; then
        echo -e "\n${RED}❌ One or more applications failed verification${NC}"
        exit 1
    fi

    echo -e "\n${GREEN}✓ All applications verified${NC}"
}

cleanup() {
    echo -e "\n${YELLOW}Cleanup reminders:${NC}"
    echo "  docker stop k3s-test && docker rm k3s-test"
    echo "  rm -f ~/.kube/k3s-config.yaml"
}

# Main execution
main() {
    check_prerequisites

    echo -e "\n${BLUE}════════════════════════════════════════${NC}"
    echo -e "${BLUE}Test Helm Template Rendering for Apps${NC}"
    echo -e "${BLUE}════════════════════════════════════════${NC}"
    test_helm_rendering

    echo -e "\n${BLUE}════════════════════════════════════════${NC}"
    echo -e "${BLUE}Setup ArgoCD${NC}"
    echo -e "${BLUE}════════════════════════════════════════${NC}"
    setup_kind_cluster
    install_argocd_cli
    install_argocd

    echo -e "\n${BLUE}════════════════════════════════════════${NC}"
    echo -e "${BLUE}Setup & Test Infrastructure${NC}"
    echo -e "${BLUE}════════════════════════════════════════${NC}"
    # TODO: Test creating infrastructure (cert-manager, kube-system, traefik)
    # and verify they sync correctly before creating service apps.

    echo -e "\n${BLUE}════════════════════════════════════════${NC}"
    echo -e "${BLUE}Setup & Test Services${NC}"
    echo -e "${BLUE}════════════════════════════════════════${NC}"
    create_applications
    verify_manifests

    cleanup
    echo -e "\n${GREEN}Testing complete!${NC}"
}

main