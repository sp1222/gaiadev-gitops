# Ephemeral application environments

This directory contains scripts for creating, promoting, and removing temporary Argo CD applications for testing application versions. The scripts apply Argo CD `Application` resources directly with `kubectl`; they are not stored under `management/`, which is recursively managed by `bootstrap/root-app.yaml`.

## Workflow

Run these commands from a machine with Tailscale connectivity to the cluster and a working `kubectl` context. Argo CD must have access to the repository. Set `APP_NAME` to a supported chart and choose the feature branch to test and the chart revision to use as the baseline:

```bash
APP_NAME=calibre # gotify, beszel, vaultwarden, uptime-kuma, or calibre
BRANCH=renovate/gotify-v3
SOURCE_BRANCH=main
```

1. Start an ephemeral environment using the selected baseline chart revision:

   ```bash
   ./server/scripts/ephemeral/start-ephemeral.sh \
     --app "$APP_NAME" \
     --branch "$BRANCH" \
     --source-branch "$SOURCE_BRANCH"
   ```

2. Wait for the generated Argo CD Application to become healthy. The start script prints a `kubectl wait` command for this.

3. Promote the environment to the candidate branch:

   ```bash
   ./server/scripts/ephemeral/promote-ephemeral.sh \
     --app "$APP_NAME" \
     --branch "$BRANCH"
   ```

4. Remove the environment when testing is complete:

   ```bash
   ./server/scripts/ephemeral/teardown-ephemeral.sh \
     --app "$APP_NAME" \
     --branch "$BRANCH"
   ```

`--source-branch` defaults to the value of `--branch`. The ephemeral values file is loaded from the same revision as the chart, so it must exist on `SOURCE_BRANCH`. If the chart's ephemeral changes are only on its feature branch, set `SOURCE_BRANCH` to that branch; in that case, promotion marks the phase as candidate but does not switch revisions. Once the changes are on `main`, set `SOURCE_BRANCH=main` to test a main baseline before promoting to the feature branch.

## Isolation and storage

- Each environment gets a branch-derived Argo CD Application name, namespace, ingress host, PV name, and PVC name. Optional `--namespace` and `--host` arguments override the derived namespace and host.
- The start script passes derived PV and PVC names as Helm parameters for single-volume charts. Calibre has three volumes; its ephemeral values derive distinct library, config, and ingest resource names from the ephemeral app name.
- Argo CD Applications and namespaces use `gaiadev.io/environment` labels: `production` for production and `ephemeral` for temporary environments. These labels support filtering and selection; Kubernetes labels do not define UI colors.
- Charts that support ephemeral deployments provide an app-specific `values-ephemeral.yaml`. Keep the ephemeral storage path separate from the production path in that file.
- The chart, ephemeral values file, and version values are all read from `--source-branch`, avoiding multiple revisions of the same repository in one Argo CD Application.
- Gotify production data uses `/mnt/vol1/nfs/gotify`; its ephemeral data uses `/mnt/vol1/nfs/gotify-ephemeral` on the NFS server.
- Beszel production data uses `/mnt/vol1/nfs/beszel`; its ephemeral data uses `/mnt/vol1/nfs/beszel-ephemeral` on the `gaiadev` node, which must have the directory available.
- Vaultwarden production data uses `/mnt/vol1/nfs/vaultwarden`; its ephemeral data uses `/mnt/vol1/nfs/vaultwarden-ephemeral` on the NFS server. The ephemeral directory must exist and be writable by Vaultwarden.
- Uptime Kuma production data uses `/mnt/vol1/nfs/uptime-kuma`; its ephemeral data uses `/mnt/vol1/nfs/uptime-kuma-ephemeral` on the `gaiadev` node, which must have the directory available.
- Calibre production data uses `/mnt/vol1/nfs/calibre-library`, `/mnt/vol1/nfs/calibre-config`, and `/mnt/vol1/nfs/calibre-ingest`; ephemeral data uses corresponding `-ephemeral` directories on the NFS server. Ensure all three directories exist and are writable.
- The script adds a 48-hour expiry annotation by default. Kubernetes does not enforce this annotation; cleanup is manual.
- Teardown removes the Argo CD Application, namespace, and branch-specific PVs (including all three Calibre PVs). It intentionally leaves application data in the storage directories.

## Supported charts

On this branch, the start, promote, and teardown scripts support **Gotify, Beszel, Vaultwarden, Uptime Kuma, and Calibre**. Other charts require their own ephemeral values and safe resource, namespace, dependency, secret, and storage configuration before they should be enabled. In particular, do not assume a chart is safe to deploy ephemerally just because its name can be passed to a script.
