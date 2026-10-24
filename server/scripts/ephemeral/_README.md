# Ephemeral application environments

This directory contains scripts for creating, promoting, and removing temporary Argo CD applications for testing application versions. The scripts apply Argo CD `Application` resources directly with `kubectl`; they are not stored under `management/`, which is recursively managed by `bootstrap/root-app.yaml`.

## Workflow

Run these commands from the repository root on a machine with Tailscale connectivity to the cluster and a working `kubectl` context. Check out the feature branch first: the start script reads that checkout's `apps/<app>/values-ephemeral.yaml` and embeds it in the Argo CD Application. Replace the example app and branch with the chart and feature branch you want to test:

1. Start an ephemeral environment using a baseline chart revision:

   ```bash
   ./server/scripts/ephemeral/start-ephemeral.sh \
     --app gotify \
     --branch renovate/gotify-v3 \
     --source-branch main
   ```

2. Wait for the generated Argo CD Application to become healthy. The start script prints a `kubectl wait` command for this.

3. Promote the environment to the candidate branch:

   ```bash
   ./server/scripts/ephemeral/promote-ephemeral.sh \
     --app gotify \
     --branch renovate/gotify-v3
   ```

4. Remove the environment when testing is complete:

   ```bash
   ./server/scripts/ephemeral/teardown-ephemeral.sh \
     --app gotify \
     --branch renovate/gotify-v3
   ```

`--source-branch` defaults to the value of `--branch`. Use it when the baseline chart should come from a different revision, such as `main`. The ephemeral values are embedded in the Application by the script, so Argo CD does not need to load different revisions of the same repository.

## Isolation and storage

- Each environment gets a branch-derived Argo CD Application name, namespace, ingress host, PV name, and PVC name. Optional `--namespace` and `--host` arguments override the derived namespace and host.
- Charts that support ephemeral deployments provide an app-specific `values-ephemeral.yaml`. Keep the ephemeral storage path separate from the production path in that file.
- The ephemeral values file comes from the local feature-branch checkout; the chart and version values are read from `--source-branch`. This lets a baseline chart use the feature branch's ephemeral override without asking Argo CD to reference different revisions of the same repository.
- For Gotify, production data uses `/mnt/vol1/nfs/gotify` and ephemeral data uses `/mnt/vol1/nfs/gotify-ephemeral` on the NFS server.
- The script adds a 48-hour expiry annotation by default. Kubernetes does not enforce this annotation; cleanup is manual.
- Teardown removes the Argo CD Application, namespace, and branch-specific PV. It intentionally leaves application data in the storage directory.

## Supported charts

On this branch, the start and promote scripts currently support **Gotify**. Other charts require their own ephemeral values and safe resource, namespace, dependency, secret, and storage configuration before they should be enabled. In particular, do not assume a chart is safe to deploy ephemerally just because its name can be passed to a script.
