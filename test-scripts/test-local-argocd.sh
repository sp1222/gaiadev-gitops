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

check_prerequisites() {
    echo -e "\n${YELLOW}Checking prerequisites...${NC}"
    
    if ! command -v docker &> /dev/null; then
        echo -e "${RED}❌ Docker is not installed${NC}"
        exit 1
    fi
    echo -e "${GREEN}✓ Docker${NC}"
    
    if ! command -v kubectl &> /dev/null; then
        echo -e "${RED}❌ kubectl is not installed${NC}"
        exit 1
    fi
    echo -e "${GREEN}✓ kubectl${NC}"
    
    if ! command -v helm &> /dev/null; then
        echo -e "${RED}❌ Helm is not installed${NC}"
        exit 1
    fi
    echo -e "${GREEN}✓ Helm${NC}"
}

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
            -v /workspace:/workspace \
            --privileged \
            rancher/k3s:latest \
            server --disable=traefik
        
        sleep 10
        echo -e "${GREEN}✓ k3s cluster started${NC}"
    fi

    mkdir -p ~/.kube
    docker cp k3s-test:/output/kubeconfig.yaml ~/.kube/k3s-config.yaml
    HOST_IP=$(docker inspect k3s-test --format '{{.NetworkSettings.IPAddress}}')
    echo "Routing kubectl through k3s container IP: $HOST_IP"
    sed -i "s/127.0.0.1/$HOST_IP/g" ~/.kube/k3s-config.yaml
    export KUBECONFIG=~/.kube/k3s-config.yaml

    echo "Waiting for API server..."
    for i in $(seq 1 30); do
        if kubectl cluster-info &>/dev/null; then
            echo -e "${GREEN}✓ API server is ready${NC}"
            break
        fi
        echo "  attempt $i/30..."
        sleep 3
    done
    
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

    # --wait only ensures pods are scheduled, not that controllers are reconciling.
    # Wait until the application-controller is actually running.
    echo "Waiting for ArgoCD application-controller..."
    kubectl rollout status statefulset/argocd-application-controller -n argocd --timeout=5m
    
    echo -e "${GREEN}✓ ArgoCD installed and ready${NC}"
}


cleanup() {
    echo -e "\n${YELLOW}Cleanup function${NC}"
    echo "To stop the k3s cluster: docker stop k3s-test && docker rm k3s-test"
    echo "To remove kubeconfig: rm ~/.kube/k3s-config.yaml"
}

# Discover services dynamically
discover_services() {
    local services=()
    for dir in apps/*/; do
        if [ -f "${dir}Chart.yaml" ]; then
            local service=$(basename "$dir")
            # Skip cert-manager and other non-deployable charts
            if [ "$service" != "cert-manager" ] && [ "$service" != "kube-system" ] && [ "$service" != "traefik" ] && [ "$service" != "variables" ]; then
                services+=("$service")
            fi
        fi
    done
    echo "${services[@]}"
}

update_helm_rendering() {
    echo -e "\n${YELLOW}Testing Helm template rendering...${NC}\n"
    
    local services=$(discover_services)
    
    for service in $services; do
        echo -e "${YELLOW}Testing: $service${NC}"
        helm template "$service" "apps/$service" \
            --values management/versions.yaml \
            --values "apps/${service}/values.yaml" \
            > "/tmp/${service}-rendered.yaml"
        
        # Extract image references
        images=$(grep -o "image: [^ ]*" "/tmp/${service}-rendered.yaml" | sort -u)
        echo -e "  ${GREEN}Images:${NC}"
        echo "$images" | sed 's/^/    /'
        echo ""
    done
}

create_applications() {
    echo -e "\n${YELLOW}Creating ArgoCD Applications...${NC}\n"
    
    export KUBECONFIG=~/.kube/k3s-config.yaml
    
    local target_revision="${GIT_BRANCH}"
    if [ -z "$target_revision" ] || [ "$target_revision" = "HEAD" ]; then
        echo -e "${RED}❌ GIT_BRANCH is not set or resolved to HEAD.${NC}"
        exit 1
    fi
    echo -e "${YELLOW}Using local workspace at: /workspace${NC}"
    
    local services=$(discover_services)
    
    for service in $services; do
        cat <<EOF | kubectl apply -f -
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: $service-test
  namespace: argocd
spec:
  project: default
  source:
    repoURL: /workspace
    path: apps/$service
    targetRevision: HEAD
    helm:
      valueFiles:
        - /workspace/management/versions.yaml
        - values.yaml
  destination:
    server: https://kubernetes.default.svc
    namespace: $service
  syncPolicy:
    automated:
      prune: false
      selfHeal: false
    syncOptions:
      - CreateNamespace=true
EOF
        echo "Created Application: $service-test"
    done
    
    echo -e "${GREEN}✓ Applications created${NC}"
}

verify_manifests() {
    echo -e "\n${YELLOW}Verifying ArgoCD Application sync status...${NC}\n"
    
    export KUBECONFIG=~/.kube/k3s-config.yaml
    
    local services=$(discover_services)
    local failed=()

    for service in $services; do
        local app="${service}-test"
        echo -e "${YELLOW}Waiting for: $app${NC}"

        local synced=false
        for i in $(seq 1 40); do
            # Pull sync and health state directly from the Application resource
            local sync_status health_status
            sync_status=$(kubectl get application "$app" -n argocd \
                -o jsonpath='{.status.sync.status}' 2>/dev/null)
            health_status=$(kubectl get application "$app" -n argocd \
                -o jsonpath='{.status.health.status}' 2>/dev/null)

            echo "  attempt $i/40 — sync: ${sync_status:-pending}, health: ${health_status:-pending}"

            if [ "$sync_status" = "Synced" ] && [ "$health_status" = "Healthy" ]; then
                echo -e "  ${GREEN}✓ $app is Synced and Healthy${NC}\n"
                synced=true
                break
            fi

            # Surface any error message early so you don't wait 40 rounds blind
            local message
            message=$(kubectl get application "$app" -n argocd \
                -o jsonpath='{.status.conditions[0].message}' 2>/dev/null)
            if [ -n "$message" ]; then
                echo -e "  ${YELLOW}  condition: $message${NC}"
            fi

            sleep 5
        done

        if [ "$synced" = false ]; then
            echo -e "  ${RED}❌ $app did not reach Synced+Healthy within timeout${NC}"
            # Dump the full status for debugging
            kubectl get application "$app" -n argocd -o yaml 2>/dev/null | \
                grep -A 20 "^status:" || true
            failed+=("$app")
        fi
    done

    if [ ${#failed[@]} -gt 0 ]; then
        echo -e "\n${RED}❌ Failed applications: ${failed[*]}${NC}"
        exit 1
    fi

    echo -e "${GREEN}✓ All applications Synced and Healthy${NC}"
}


# Main execution
main() {
    check_prerequisites
    
    echo -e "\n${YELLOW}Running all test methods...${NC}"
    
    echo -e "\n${BLUE}════════════════════════════════════════${NC}"
    echo -e "${BLUE}Test Helm Template Rendering for Apps${NC}"
    echo -e "${BLUE}════════════════════════════════════════${NC}"
    update_helm_rendering
    
    echo -e "\n${BLUE}════════════════════════════════════════${NC}"
    echo -e "${BLUE}Setup ArgoCD${NC}"
    echo -e "${BLUE}════════════════════════════════════════${NC}"
    setup_kind_cluster
    install_argocd
    
    echo -e "\n${BLUE}════════════════════════════════════════${NC}"
    echo -e "${BLUE}Setup & Test Infrastructure${NC}"
    echo -e "${BLUE}════════════════════════════════════════${NC}"
    # TODO: Test creating infrastructure (cert-manager, kube-system, traefik) and verify they sync correctly before creating service apps
    
    echo -e "\n${BLUE}════════════════════════════════════════${NC}"
    echo -e "${BLUE}Setup & Test Services${NC}"
    echo -e "${BLUE}════════════════════════════════════════${NC}"
    create_applications
    verify_manifests
    cleanup
    
    echo -e "\n${GREEN}Testing complete!${NC}"
}

main
