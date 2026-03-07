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
NC='\033[0m' # No Color

# Check prerequisites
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



# Option 2: Full k3s + ArgoCD setup
setup_kind_cluster() {
    echo -e "\n${YELLOW}Setting up local k3s cluster...${NC}\n"
    
    # Check if cluster already exists
    if docker ps | grep -q "k3s"; then
        echo "k3s container already running"
    else
        echo "Starting k3s in Docker..."
        docker run -d --name k3s-test \
            -p 6443:6443 \
            -p 80:80 \
            -p 443:443 \
            -e K3S_KUBECONFIG_MODE=644 \
            -e K3S_KUBECONFIG_OUTPUT=/output/kubeconfig.yaml \
            -e GIT_BRANCH="$GIT_BRANCH" \
            -v /tmp/k3s:/output \
            --privileged \
            rancher/k3s:latest \
            server --disable=traefik
        
        sleep 10
        
        echo -e "${GREEN}✓ k3s cluster started${NC}"
    fi

    # Always set up kubeconfig, whether container was new or already running
    mkdir -p ~/.kube
    docker cp k3s-test:/output/kubeconfig.yaml ~/.kube/k3s-config.yaml
    export KUBECONFIG=~/.kube/k3s-config.yaml
    sed -i "s/0.0.0.0/127.0.0.1/g" ~/.kube/k3s-config.yaml
    
    echo -e "${GREEN}✓ k3s cluster ready${NC}"
}

install_argocd() {
    echo -e "\n${YELLOW}Installing ArgoCD...${NC}\n"
    
    export KUBECONFIG=~/.kube/k3s-config.yaml
    
    # Create argocd namespace
    kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
    
    # Add ArgoCD Helm repo
    helm repo add argocd https://argoproj.github.io/argo-helm
    helm repo update
    
    # Install ArgoCD
    helm upgrade --install argocd argocd/argo-cd \
        -n argocd \
        --set server.insecure=true \
        --wait \
        --timeout 5m
    
    echo -e "${GREEN}✓ ArgoCD installed${NC}"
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

# Update the test_helm_rendering and create_applications functions to use dynamic services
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
    
    # Use the PR/current branch so ArgoCD tests the actual changed versions
    local target_revision="${GIT_BRANCH}"
    if [ -z "$target_revision" ] || [ "$target_revision" = "HEAD" ]; then
        echo -e "${RED}❌ GIT_BRANCH is not set or resolved to HEAD.${NC}"
        echo -e "${RED}   This would test main instead of the PR branch.${NC}"
        echo -e "${RED}   Ensure GIT_BRANCH is exported before calling this script.${NC}"
        exit 1
    fi
    echo -e "${YELLOW}Using targetRevision: $target_revision${NC}"
    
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
  sources:
    - repoURL: git@github.com:sp1222/gaiadev-gitops.git
      path: apps/$service
      targetRevision: $target_revision
      helm:
        valueFiles:
          - $gitops/management/versions.yaml
          - values.yaml
    - repoURL: 'git@github.com:sp1222/gaiadev-gitops.git'
      targetRevision: $target_revision
      ref: gitops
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
    echo -e "\n${YELLOW}Verifying rendered manifests...${NC}\n"
    
    export KUBECONFIG=~/.kube/k3s-config.yaml
    
    # Get the rendered manifests from ArgoCD
    sleep 5
    
    local services=$(discover_services)
    
    for service in $services; do
        local app="${service}-test"
        echo -e "${YELLOW}Application: $app${NC}"
        
        # Get manifests
        argocd app manifests "$app" 2>/dev/null || echo "ArgoCD CLI not available, using kubectl..."
        
        # Alternatively, show what's deployed
        kubectl get deployment -A 2>/dev/null | grep "$service" || echo "  (Not yet synced)"
    done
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
