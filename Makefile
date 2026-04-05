.PHONY: help build test-helm test-argocd test-all clean

help:
	@echo "GitOps Test Commands"
	@echo "===================="
	@echo ""
	@echo "Docker Testing:"
	@echo "  make build              - Build Docker image"
	@echo "  make test-helm          - Run Helm validation in Docker"
	@echo "  make test-argocd        - Run ArgoCD test in Docker"
	@echo "  make test-all           - Run all tests in Docker"
	@echo "  make shell              - Start interactive Docker shell"
	@echo "  make clean              - Clean up test outputs and containers"
	@echo ""
	@echo "Local Testing (requires tools installed):"
	@echo "  ./test-scripts/test-helm-local.sh    - Run Helm validation locally"
	@echo "  ./test-scripts/test-local-argocd.sh  - Run ArgoCD test locally"

build:
	docker build -t gaiadev-gitops:latest .

test-helm: build
	docker run --rm -v $$(pwd):/workspace gaiadev-gitops:latest \
		bash -c "cd /workspace && ./test-scripts/test-helm-local.sh"

test-argocd: build
	docker run --rm -it \
		-v $$(pwd):/workspace \
		-v /var/run/docker.sock:/var/run/docker.sock \
		-e DOCKER_HOST=unix:///var/run/docker.sock \
		gaiadev-gitops:latest \
		bash -c "cd /workspace && ./test-scripts/test-local-argocd.sh"

test-all: build
	@echo "Running Helm test..."
	docker run --rm -v $$(pwd):/workspace gaiadev-gitops:latest \
		bash -c "cd /workspace && ./test-scripts/test-helm-local.sh"
	@echo ""
	@echo "Running ArgoCD test..."
	docker run --rm -it \
		-v $$(pwd):/workspace \
		-v /var/run/docker.sock:/var/run/docker.sock \
		-e DOCKER_HOST=unix:///var/run/docker.sock \
		gaiadev-gitops:latest \
		bash -c "cd /workspace && ./test-scripts/test-local-argocd.sh"

shell: build
	docker-compose run --rm test

clean:
	rm -rf test-scripts/test-output/
	docker stop k3s-test 2>/dev/null || true
	docker rm k3s-test 2>/dev/null || true
	rm -f .kubeconfig
