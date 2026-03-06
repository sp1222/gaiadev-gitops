# Docker Testing Guide

This repository can be tested entirely within Docker containers, eliminating the need to install Helm, kubectl, and other tools locally.

## Quick Start

### Option 1: Using the Helper Script (Recommended)

```bash
# Run Helm validation test
./run-tests-docker.sh helm

# Run ArgoCD test (requires Docker socket)
./run-tests-docker.sh argocd

# Run both tests
./run-tests-docker.sh both

# Start interactive container shell
docker-compose run --rm test
```

### Option 2: Using Docker Compose

```bash
# Start an interactive shell
docker-compose run --rm test

# Inside the container:
cd /workspace
./test-scripts/test-helm-local.sh        # Run Helm test
./test-scripts/test-local-argocd.sh      # Run ArgoCD test (interactive)
```

### Option 3: Direct Docker Commands

```bash
# Build the image
docker build -t gaiadev-gitops:latest .

# Run Helm test
docker run --rm -v $(pwd):/workspace gaiadev-gitops:latest \
  bash -c "cd /workspace && ./test-scripts/test-helm-local.sh"

# Run ArgoCD test (needs Docker socket for k3s)
docker run --rm -v $(pwd):/workspace -v /var/run/docker.sock:/var/run/docker.sock \
  -e DOCKER_HOST=unix:///var/run/docker.sock \
  gaiadev-gitops:latest \
  bash -c "cd /workspace && ./test-scripts/test-local-argocd.sh"
```

## What's Included

The Docker image includes:
- **Helm** - For template rendering and validation
- **kubectl** - For Kubernetes operations
- **Docker CLI** - For k3s cluster setup (via socket mount)
- **yq** - For YAML processing and querying
- **Git** - For repository operations
- **curl** - For downloading resources

## Requirements

- Docker installed (for running containers)
- For ArgoCD tests: Docker socket access (`/var/run/docker.sock`)

## Volume Mounts

- `/workspace` - Your repository (read/write)
- `/var/run/docker.sock` - (Optional, for ArgoCD k3s setup)

## Environment Variables

- `KUBECONFIG` - Set to `/workspace/.kubeconfig` (auto-configured)
- `DOCKER_HOST` - Set to `unix:///var/run/docker.sock` when using Docker-in-Docker

## Troubleshooting

### ArgoCD test fails with "k3s container already running"

```bash
# Clean up previous k3s containers
docker stop k3s-test 2>/dev/null || true
docker rm k3s-test 2>/dev/null || true

# Then re-run the test
./run-tests-docker.sh argocd
```

### Test output files not visible on host

Test outputs are written to `test-output/` directory which is mounted from the container.

### Docker socket permission denied

On Linux, you may need to add your user to the docker group:

```bash
sudo usermod -aG docker $USER
newgrp docker
```

## CI/CD Integration

To use in GitHub Actions or other CI systems:

```yaml
# Example GitHub Actions workflow
- name: Run Helm tests in Docker
  run: |
    docker build -t gaiadev-gitops:latest .
    docker run --rm -v $(pwd):/workspace gaiadev-gitops:latest \
      bash -c "cd /workspace && ./test-scripts/test-helm-local.sh"
```

## Notes

- The Helm test (`test-scripts/test-helm-local.sh`) runs completely within the container and requires no host tools
- The ArgoCD test (`test-scripts/test-local-argocd.sh`) optionally sets up a full k3s + ArgoCD stack, which requires Docker socket access
- All test outputs are preserved in the `test-output/` directory

# Quick Docker Testing Reference

## Fastest Way to Run Tests

```bash
# Run Helm test in Docker (recommended)
make test-helm

# Run ArgoCD test in Docker
make test-argocd

# Run both tests
make test-all

# Interactive container shell
make shell
```

## Using the Helper Script

```bash
./run-tests-docker.sh helm        # Helm test only
./run-tests-docker.sh argocd      # ArgoCD test only
./run-tests-docker.sh both        # Both tests
```

## Using Docker Compose

```bash
docker-compose run --rm test bash
# Then inside the container:
./test-helm-local.sh
./test-local-argocd.sh
```

## Direct Docker Commands

```bash
# Build
docker build -t gaiadev-gitops:latest .

# Helm test
docker run --rm -v $(pwd):/workspace gaiadev-gitops:latest \
  bash -c "cd /workspace && ./test-helm-local.sh"

# ArgoCD test (needs Docker socket)
docker run --rm -it -v $(pwd):/workspace \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -e DOCKER_HOST=unix:///var/run/docker.sock \
  gaiadev-gitops:latest bash -c "cd /workspace && ./test-local-argocd.sh"
```

## What's Inside the Image

- Alpine Linux 3.19
- Helm 3.20+ 
- kubectl 1.35+
- yq 4.52+
- Docker CLI
- Git, curl, bash, grep, sed

## Test Outputs

All test outputs are saved to `test-output/` directory:
- `gotify-rendered.yaml`
- `vaultwarden-rendered.yaml`
- `uptime-kuma-rendered.yaml`
- `beszel-rendered.yaml`

## Troubleshooting

**ArgoCD test complains about existing k3s container:**
```bash
make clean
```

**Permission denied on Docker socket:**
```bash
sudo usermod -aG docker $USER
newgrp docker
```

**Want to explore inside the container:**
```bash
make shell
# or
docker-compose run --rm test
```

## Files Created

- **Dockerfile** - Container image with all required tools
- **docker-compose.yml** - Easy container orchestration
- **run-tests-docker.sh** - Helper script for running tests
- **Makefile** - Convenient make targets
- **.dockerignore** - Optimize build context
- **DOCKER_TESTING.md** - Detailed documentation
