#!/bin/bash

# Simple Local Helm Test - Tests Helm rendering locally
# This validates that your values files merge correctly
# Requires: helm

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}════════════════════════════════════════${NC}"
echo -e "${BLUE}  Helm Values Merge Test${NC}"
echo -e "${BLUE}════════════════════════════════════════${NC}\n"

# Check if Helm is installed
if ! command -v helm &> /dev/null; then
    echo "ERROR: Helm is required. Install it with: curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash"
    exit 1
fi

echo -e "${YELLOW}Testing Helm template rendering with merged values...${NC}\n"

# Discover services dynamically by finding directories with Chart.yaml
SERVICES=()
for dir in infrastructure/*/; do
    if [ -f "${dir}Chart.yaml" ]; then
        service=$(basename "$dir")
        # Skip cert-manager and other non-deployable charts
        if [ "$service" != "cert-manager" ] && [ "$service" != "kube-system" ] && [ "$service" != "traefik" ] && [ "$service" != "variables" ]; then
            SERVICES+=("$service")
        fi
    fi
done

if [ ${#SERVICES[@]} -eq 0 ]; then
    echo "ERROR: No services found. Check infrastructure/ directory."
    exit 1
fi

echo -e "${BLUE}Services to test: ${SERVICES[@]}${NC}\n"

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

for service in "${SERVICES[@]}"; do
    echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}Service: ${service}${NC}"
    echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
    
    # Create output directory
    mkdir -p test-output
    
    # Render templates
    echo -e "${YELLOW}Rendering Helm templates...${NC}"
    helm template "$service" "infrastructure/$service" \
        --values infrastructure/variables/versions-values.yaml \
        --values "infrastructure/variables/${service}-values.yaml" \
        > "test-output/${service}-rendered.yaml" 2>&1
    
    echo -e "${GREEN}✓ Templates rendered${NC}\n"
    
    # Extract image lines
    echo -e "${YELLOW}Image references in rendered manifest:${NC}"
    if grep -E "^\s+image:" "test-output/${service}-rendered.yaml"; then
        echo ""
    fi
    
    # Check if versions are pinned (not 'latest')
    if grep -q "image:.*:latest" "test-output/${service}-rendered.yaml"; then
        echo -e "${YELLOW}⚠ WARNING: Found 'latest' tag!${NC}\n"
    else
        echo -e "${GREEN}✓ All images are pinned (no 'latest' tags)${NC}\n"
    fi
    
    # Validate YAML
    echo -e "${YELLOW}Validating YAML syntax...${NC}"
    if helm lint "infrastructure/$service" \
        --values infrastructure/variables/versions-values.yaml \
        --values "infrastructure/variables/${service}-values.yaml" &> /dev/null; then
        echo -e "${GREEN}✓ YAML is valid${NC}\n"
    else
        echo -e "${YELLOW}⚠ Lint warnings (check output above)${NC}\n"
    fi
done

echo ""
echo -e "${YELLOW}Testing chart versions...${NC}"
echo "Verifying cert-manager chart version matches versions-values.yaml..."

# Extract version from versions-values.yaml
versions_file_version=$(grep -A 2 "name: cert-manager" infrastructure/variables/versions-values.yaml | grep "version:" | sed 's/.*version: "\([^"]*\)".*/\1/')

# Extract version from cert-manager.yaml
argocd_file_version=$(grep "targetRevision:" management/cert-manager.yaml | head -1 | sed 's/.*targetRevision: \([^ ]*\).*/\1/')

if [ "$versions_file_version" != "$argocd_file_version" ]; then
    echo -e "${YELLOW}⚠ WARNING: cert-manager version mismatch!${NC}"
    echo "  versions-values.yaml: $versions_file_version"
    echo "  cert-manager.yaml:    $argocd_file_version"
    echo ""
    echo -e "${YELLOW}To fix, update management/cert-manager.yaml targetRevision to:${NC}"
    echo "  targetRevision: $versions_file_version"
else
    echo -e "${GREEN}✓ cert-manager chart version is in sync ($argocd_file_version)${NC}"
fi

echo -e "${BLUE}════════════════════════════════════════${NC}"
echo -e "${GREEN}Testing Complete!${NC}"
echo -e "${BLUE}════════════════════════════════════════${NC}\n"

echo ""

echo -e "${YELLOW}Rendered manifests saved to: test-output/${NC}\n"

echo -e "To inspect a specific service's rendered output:"
echo -e "  ${BLUE}cat test-output/gotify-rendered.yaml${NC}\n"

echo -e "To verify all images came from versions-values.yaml:"
echo -e "  ${BLUE}grep 'image:' test-output/*-rendered.yaml${NC}\n"
