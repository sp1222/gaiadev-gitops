.PHONY: help build test-helm test-argocd test-all clean

help:
	@echo "GitOps Test Commands"
	@echo "===================="
	@echo ""
	@echo "Docker Testing:"
	@echo "  make build                                 - Build Docker image"
	@echo "  make test-helm                             - Run Helm validation in Docker"
	@echo "  make test-argocd [GIT_BRANCH=branch_name]  - Run ArgoCD test in Docker for specified branch in GitHub"
	@echo "  make test-all [GIT_BRANCH=branch_name]     - Run all tests in Docker for specified branch in GitHub"
	@echo "  make shell                                 - Start interactive Docker shell"
	@echo "  make clean                                 - Clean up test outputs and containers"

build:
	docker build -t gaiadev-gitops:latest .

test-helm: build
	@echo "Running Helm test..."
	docker run --rm \
		-v $$(pwd):/workspace \
		gaiadev-gitops:latest \
		bash -c "cd /workspace && ./test-scripts/test-helm-local.sh"
	@echo ""

test-argocd: build
ifeq ($(strip $(GIT_BRANCH)),)
	$(error GIT_BRANCH is not set. Usage: make test-argocd GIT_BRANCH=branch_name)
endif
	@echo "Fetching latest and checking out branch: $(GIT_BRANCH)..."
	git fetch origin
	git checkout $(GIT_BRANCH)
	git pull origin $(GIT_BRANCH)
	@echo "Running ArgoCD test for branch: $(GIT_BRANCH)..."
	docker run --rm -it \
		--name argo-test \
		-v $$(pwd):/workspace \
		-v /var/run/docker.sock:/var/run/docker.sock \
		-e DOCKER_HOST=unix:///var/run/docker.sock \
		-e GIT_BRANCH=$(GIT_BRANCH) \
		-e HOST_WORKSPACE=$$(pwd) \
		gaiadev-gitops:latest \
		bash -c "cd /workspace && ./test-scripts/test-local-argocd.sh"
	@echo ""

test-all: build
ifeq ($(strip $(GIT_BRANCH)),)
	$(error GIT_BRANCH is not set. Usage: make test-all GIT_BRANCH=branch_name)
endif
	@echo "Starting all tests..."
	$(MAKE) test-helm
	$(MAKE) test-argocd GIT_BRANCH=$(GIT_BRANCH)

shell: build
	docker-compose run --rm test

clean:
	rm -rf test-output/
	docker stop k3s-test 2>/dev/null || true
	docker rm k3s-test 2>/dev/null || true
	rm -f .kubeconfig
