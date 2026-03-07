.PHONY: help build test-helm test-argocd test-all clean

help:
	@echo "GitOps Test Commands"
	@echo "===================="
	@echo ""
	@echo "Docker Testing:"
	@echo "  make build              						- Build Docker image"
	@echo "  make test-helm          						- Run Helm validation in Docker"
	@echo "  make test-argocd [GIT_BRANCH=branch_name]      - Run ArgoCD test in Docker for specified branch in GitHub"
	@echo "  make test-all [GIT_BRANCH=branch_name]			- Run all tests in Docker for specified branch in GitHub"
	@echo "  make shell              						- Start interactive Docker shell"
	@echo "  make clean              						- Clean up test outputs and containers"

build:
	docker build -t gaiadev-gitops:latest .

test-helm: build
	docker run --rm -v $$(pwd):/workspace gaiadev-gitops:latest \
		bash -c "cd /workspace && ./test-scripts/test-helm-local.sh"

test-argocd: build
	ifndef GIT_BRANCH
		$(error GIT_BRANCH is not set. Usage: make test-argocd GIT_BRANCH=branch_name)
	endif
	docker run --rm -it \
		-v $$(pwd):/workspace \
		-v /var/run/docker.sock:/var/run/docker.sock \
		-e DOCKER_HOST=unix:///var/run/docker.sock \
		-e GIT_BRANCH=$$GIT_BRANCH \
		gaiadev-gitops:latest \
		bash -c "cd /workspace && ./test-scripts/test-local-argocd.sh"

test-all: build
	@echo "Running Helm test..."
	docker run --rm -v $$(pwd):/workspace gaiadev-gitops:latest \
		bash -c "cd /workspace && ./test-scripts/test-helm-local.sh"
	@echo ""
	ifndef GIT_BRANCH
		$(error GIT_BRANCH is not set. Usage: make test-all GIT_BRANCH=branch_name)
	endif
	@echo "Running ArgoCD test..."
	docker run --rm -it \
		-v $$(pwd):/workspace \
		-v /var/run/docker.sock:/var/run/docker.sock \
		-e DOCKER_HOST=unix:///var/run/docker.sock \
		-e GIT_BRANCH=$$GIT_BRANCH \
		gaiadev-gitops:latest \
		bash -c "cd /workspace && ./test-scripts/test-local-argocd.sh"

shell: build
	docker-compose run --rm test

clean:
	rm -rf test-output/
	docker stop k3s-test 2>/dev/null || true
	docker rm k3s-test 2>/dev/null || true
	rm -f .kubeconfig
