#!/bin/bash

# Helper script to run tests in Docker container
# Usage: ./run-tests-docker.sh [helm|argocd|both]

set -e

COMMAND="${1:-helm}"
IMAGE_NAME="gaiadev-gitops:latest"
CONTAINER_NAME="gaiadev-test-${RANDOM}"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}════════════════════════════════════════${NC}"
echo -e "${BLUE}  GitOps Tests in Docker${NC}"
echo -e "${BLUE}════════════════════════════════════════${NC}\n"

# Build image
echo -e "${YELLOW}Building Docker image...${NC}"
docker build -t "$IMAGE_NAME" .
echo -e "${GREEN}✓ Image built${NC}\n"

# Run tests
case "$COMMAND" in
  helm)
    echo -e "${YELLOW}Running Helm validation test...${NC}\n"
    docker run --rm \
      -v "$(pwd)":/workspace \
      -e KUBECONFIG=/workspace/.kubeconfig \
      "$IMAGE_NAME" \
      bash -c "cd /workspace && chmod +x test-scripts/test-helm-local.sh && ./test-scripts/test-helm-local.sh"
    ;;
  
  argocd)
    echo -e "${YELLOW}Running ArgoCD test...${NC}"
    echo -e "${YELLOW}Note: This requires Docker socket access for k3s setup${NC}\n"
    docker run --rm \
      -v "$(pwd)":/workspace \
      -v /var/run/docker.sock:/var/run/docker.sock \
      -e KUBECONFIG=/workspace/.kubeconfig \
      -e DOCKER_HOST=unix:///var/run/docker.sock \
      -it \
      "$IMAGE_NAME" \
      bash -c "cd /workspace && chmod +x test-scripts/test-local-argocd.sh && ./test-scripts/test-local-argocd.sh"
    ;;
  
  both)
    echo -e "${YELLOW}Running all tests...${NC}\n"
    docker run --rm \
      -v "$(pwd)":/workspace \
      -v /var/run/docker.sock:/var/run/docker.sock \
      -e KUBECONFIG=/workspace/.kubeconfig \
      -e DOCKER_HOST=unix:///var/run/docker.sock \
      "$IMAGE_NAME" \
      bash -c "cd /workspace && chmod +x test-scripts/test-helm-local.sh && ./test-scripts/test-helm-local.sh"
    
    docker run --rm \
      -v "$(pwd)":/workspace \
      -v /var/run/docker.sock:/var/run/docker.sock \
      -e KUBECONFIG=/workspace/.kubeconfig \
      -e DOCKER_HOST=unix:///var/run/docker.sock \
      -it \
      "$IMAGE_NAME" \
      bash -c "cd /workspace && chmod +x test-scripts/test-local-argocd.sh && ./test-scripts/test-local-argocd.sh"
    ;;
  
  *)
    echo -e "${YELLOW}Usage: ./run-tests-docker.sh [helm|argocd|both|interactive]${NC}"
    echo ""
    echo "  helm         - Run Helm validation test only"
    echo "  argocd       - Run ArgoCD test (requires Docker socket)"
    echo "  both         - Run both tests"
    echo "  interactive  - Start interactive container shell"
    exit 1
    ;;
esac

echo -e "\n${GREEN}✓ Testing complete!${NC}"
