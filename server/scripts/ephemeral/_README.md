# Ephemeral Gotify test environment

This directory documents the flow for deploying an ephemeral application. Ephemeral ArgoCD Applications are created directly with `kubectl`; they are intentionally not stored under `management/`, because `bootstrap/root-app.yaml` recursively manages that directory.

## Why this exists

The app under `apps/gotify` has been lightly parameterized so that it can be rendered into an isolated namespace and subdomain, without altering the live production Gotify configuration.

## How to use

1. Connect the workstation to Tailscale and select a kubeconfig that reaches the k3s API.
2. Create a feature-named ephemeral from the stable `main` baseline:

	`./scripts/ephemeral/start-ephemeral.sh --app gotify --branch renovate/gotify-v3 --source-branch main`

3. Wait for the generated ArgoCD Application to become healthy.
4. Promote the same namespace to the candidate branch:

	`./scripts/ephemeral/promote-ephemeral.sh --app gotify --branch renovate/gotify-v3`

5. Tear it down when finished:

	`./scripts/ephemeral/teardown-ephemeral.sh --app gotify --branch renovate/gotify-v3`

## Notes

- This does not touch the wildcard cert configuration.
- The namespace and host are intentionally isolated from the live `gotify.gaiadev` service.
- The shared ephemeral storage path is `/mnt/vol1/nfs/gotify-ephemeral`; branch-specific PV/PVC names prevent Kubernetes object collisions while reusing the limited NFS space.
- `start-ephemeral.sh` defaults to a 48-hour expiry annotation. Kubernetes does not enforce that annotation by itself; cleanup is currently manual.

## Currently supported charts

The scripts currently support `gotify`, `beszel`, `calibre`, `uptime-kuma`, and `vaultwarden`.

Homarr, Immich, and Seafile need namespace-safe sealed-secret handling and dependency-specific overrides before they can be cloned safely. MCP contains a credential-bearing Secret and Local-AI uses node-local GPU storage, so both are intentionally rejected by the scripts until those concerns are designed explicitly.
