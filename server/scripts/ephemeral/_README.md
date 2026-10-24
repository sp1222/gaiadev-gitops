# Ephemeral application environments

This directory contains scripts for creating, promoting, and removing temporary Argo CD applications for testing application versions. The scripts apply Argo CD `Application` resources directly with `kubectl`; they are not stored under `management/`, which is recursively managed by `bootstrap/root-app.yaml`.

## Workflow

Run these commands from a machine with Tailscale connectivity to the cluster and a working `kubectl` context. Argo CD must have access to the repository. Replace the example app and branch with the chart and feature branch you want to test:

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

`--source-branch` defaults to the value of `--branch`. Use it when the baseline chart should come from a different revision, such as `main`. The ephemeral values file is loaded by Argo CD from the same revision as the chart, so it must exist on `--source-branch`. For example, merge the app's `values-ephemeral.yaml` into `main` before using `--source-branch main`.

## Isolation and storage

- Each environment gets a branch-derived Argo CD Application name, namespace, ingress host, PV name, and PVC name. Optional `--namespace` and `--host` arguments override the derived namespace and host.
- Argo CD Applications and namespaces use `gaiadev.io/environment` labels: `production` for production and `ephemeral` for temporary environments. These labels support filtering and selection; Kubernetes labels do not define UI colors.
- Charts that support ephemeral deployments provide an app-specific `values-ephemeral.yaml`. Keep the ephemeral storage path separate from the production path in that file.
- The chart, ephemeral values file, and version values are all read from `--source-branch`, avoiding multiple revisions of the same repository in one Argo CD Application.
- For Gotify, production data uses `/mnt/vol1/nfs/gotify` and ephemeral data uses `/mnt/vol1/nfs/gotify-ephemeral` on the NFS server.
- The script adds a 48-hour expiry annotation by default. Kubernetes does not enforce this annotation; cleanup is manual.
- Teardown removes the Argo CD Application, namespace, and branch-specific PV. It intentionally leaves application data in the storage directory.

## Supported charts

On this branch, the start and promote scripts currently support **Gotify**. Other charts require their own ephemeral values and safe resource, namespace, dependency, secret, and storage configuration before they should be enabled. In particular, do not assume a chart is safe to deploy ephemerally just because its name can be passed to a script.
