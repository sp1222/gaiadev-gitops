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
- `start-ephemeral.sh` reads the chart and version values from `--source-branch`, then fetches and embeds Gotify's `values-ephemeral.yaml` from the selected branch into the generated Application. This allows a `main` baseline to use the ephemeral storage override before it is merged into `main`, without Argo CD referencing multiple revisions of the same repository. The machine running the script must have Git credentials that can read the repository. Branch-specific PV/PVC names prevent Kubernetes object collisions; the ephemeral configuration points to a separate storage directory from production.
- `start-ephemeral.sh` defaults to a 48-hour expiry annotation. Kubernetes does not enforce that annotation by itself; cleanup is currently manual.
