# Ephemeral application test environment

This document covers the Gotify ephemeral workflow on this branch. Ephemeral ArgoCD Applications are created directly with `kubectl`; they are intentionally not stored under `management/`, because `bootstrap/root-app.yaml` recursively manages that directory.

## Why this exists

Gotify has a `values-ephemeral.yaml` override so the ephemeral deployment uses its own storage directory, without altering the live production configuration. The script assigns isolated names and a namespace to the ephemeral resources.

## How to use

1. Connect the workstation to Tailscale and select a kubeconfig that reaches the k3s API.
2. Create a feature-named ephemeral from the stable `main` baseline:

	`./server/scripts/ephemeral/start-ephemeral.sh --app gotify --branch renovate/gotify-v3 --source-branch main`

3. Wait for the generated ArgoCD Application to become healthy.
4. Promote the same namespace to the candidate branch:

	`./server/scripts/ephemeral/promote-ephemeral.sh --app gotify --branch renovate/gotify-v3`

5. Tear it down when finished:

	`./server/scripts/ephemeral/teardown-ephemeral.sh --app gotify --branch renovate/gotify-v3`

Gotify's `values-ephemeral.yaml` points to `/mnt/vol1/nfs/gotify-ephemeral` on the NFS server.

## Notes

- This does not touch the wildcard cert configuration.
- The namespace and host are intentionally isolated from the live `gotify.gaiadev` service.
- Production and ephemeral Argo CD Applications and namespaces are marked with `gaiadev.io/environment=production` and `gaiadev.io/environment=ephemeral`, respectively. These labels are useful for filtering, but Argo CD does not expose configurable colors for label chips.
- `start-ephemeral.sh` configures Argo CD to load Gotify's `values-ephemeral.yaml` alongside the chart and version values from `--source-branch`. The override must exist on that revision; merge it into `main` before using `--source-branch main`. This avoids asking Argo CD to reference multiple revisions of the same repository. Branch-specific PV/PVC names prevent Kubernetes object collisions; the ephemeral configuration points to a separate storage directory from production.
- `start-ephemeral.sh` defaults to a 48-hour expiry annotation. Kubernetes does not enforce that annotation by itself; cleanup is currently manual.
