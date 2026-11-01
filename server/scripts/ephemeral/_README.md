# Ephemeral application environments

This directory contains scripts for creating, promoting, and removing temporary Argo CD applications for testing application versions. The scripts apply Argo CD `Application` resources directly with `kubectl`; they are not stored under `management/`, which is recursively managed by `bootstrap/root-app.yaml`.

## Workflow

Run these commands from a machine with Tailscale connectivity to the cluster and a working `kubectl` context. Argo CD must have access to the repository. Set `APP_NAME` to a supported chart and choose the feature branch to test and the chart revision to use as the baseline:

```bash
APP_NAME=gotify # gotify, beszel, vaultwarden, uptime-kuma, calibre, homarr, seafile, or immich
BRANCH=gotify-v3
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
     --branch "$BRANCH" \
     --source-branch "renovate/gotify-v3"
   ```

4. Remove the environment when testing is complete:

   ```bash
   ./server/scripts/ephemeral/teardown-ephemeral.sh \
     --app "$APP_NAME" \
     --branch "$BRANCH"
   ```

`--branch` is the short, normalized label used to derive the ephemeral Application name and namespace; keep it short enough that the resulting Helm release name is at most 53 characters. `--source-branch` selects the Git revision deployed by Argo CD and defaults to `--branch` when omitted. Promotion uses `--branch` to find the running ephemeral Application and `--source-branch` to choose its candidate revision, so the two can differ (for example, `--branch homarr-2-x --source-branch renovate/ghcr.io-homarr-labs-homarr-2.x`). The ephemeral values file is loaded from the same revision as the chart, so it must exist on the selected source branch. If the chart's ephemeral changes are only on its feature branch, use that feature branch as the initial source; promotion can still target a different candidate revision once the ephemeral values are available there.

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
- Homarr production data uses `/mnt/vol1/nfs/homarr`; its ephemeral data uses `/mnt/vol1/nfs/homarr-ephemeral` on the NFS server. Ensure the ephemeral directory exists and is writable.
- Seafile production data uses `/mnt/vol1/nfs/seafile-data` and `/mnt/vol1/nfs/seafile-mariadb`; ephemeral data uses `/mnt/vol1/nfs/seafile-data-ephemeral` and `/mnt/vol1/nfs/seafile-mariadb-ephemeral` on the NFS server. Create both ephemeral directories before starting Seafile.
- Immich production data uses `/mnt/vol1/nfs/immich-redis`, `/mnt/vol1/nfs/immich-postgres`, `/mnt/vol1/nfs/immich-library`, and `/mnt/vol1/nfs/immich-ml`; ephemeral data uses the corresponding `-ephemeral` directories on the NFS server. Create all four ephemeral directories before starting Immich.
- **Secret handling for ephemeral apps:** Each secret-bearing app needs a server-local plaintext Kubernetes Secret YAML source and a separately sealed output for each ephemeral namespace. Keep the source outside Git, set permissions to `600`, and place it at `server/scripts/ephemeral/<app>/<app>-secret.yaml`. The Secret's `metadata.name` must match the name the app's chart expects, and `metadata.namespace` must be `__EPHEMERAL_NAMESPACE__`. Use only disposable test credentials in ephemeral environments.

  ```bash
  APP_NAME=homarr
  BRANCH=homarr-ephemeral-templating
  chmod 600 "./server/scripts/ephemeral/${APP_NAME}/${APP_NAME}-secret.yaml"
  ./server/scripts/ephemeral/start-ephemeral.sh \
    --app "$APP_NAME" \
    --branch "$BRANCH"
  ```

  For an app wired into the secret workflow, start invokes `prepare-ephemeral-secret.sh` before applying its Argo CD Application. The helper selects `<app>/<app>-secret.yaml` based on `--app`, substitutes the generated namespace, fetches the Sealed Secrets public certificate from the current Kubernetes context, and writes `<app>/<app>-ephemeral-<branch>.yaml`. Set `KUBESEAL_CERT` to use a saved certificate instead. Strict-scope ciphertext is bound to the Secret name and namespace, so do not reuse one sealed file in another namespace. The source YAML and generated SealedSecret YAML must both stay out of Git.

  Seafile uses this workflow with `APP_NAME=seafile` and a `seafile-secrets` Secret containing `admin-email`, `admin-password`, `db-root-password`, and `jwt-private-key`. Create `server/scripts/ephemeral/seafile/seafile-secret.yaml` on the server, restrict it to mode `600`, then start with `--app seafile`. Automatic secret preparation, application, and teardown are wired for Homarr, Seafile, and Immich; other secret-bearing apps need app-specific helper validation and lifecycle integration before using this workflow.
- Immich uses an `immich-secret` Secret containing `DB_PASSWORD`. Create `server/scripts/ephemeral/immich/immich-secret.yaml` on the server with this structure, replace the placeholder with a disposable test password, and restrict the file to mode `600`:

  ```yaml
  apiVersion: v1
  kind: Secret
  metadata:
    name: immich-secret
    namespace: __EPHEMERAL_NAMESPACE__
  type: Opaque
  stringData:
    DB_PASSWORD: replace-with-disposable-test-password
  ```

  Start Immich with `--app immich`; secret preparation, application, and teardown are wired into the scripts.
- The script adds a 48-hour expiry annotation by default. Kubernetes does not enforce this annotation; cleanup is manual.
- Teardown removes the Argo CD Application, namespace, and branch-specific PVs (including all three Calibre PVs). It intentionally leaves application data in the storage directories.

## Supported charts

On this branch, the start, promote, and teardown scripts support **Gotify, Beszel, Vaultwarden, Uptime Kuma, Calibre, Homarr, Seafile, and Immich**. Other charts require their own ephemeral values and safe resource, namespace, dependency, secret, and storage configuration before they should be enabled. In particular, do not assume a chart is safe to deploy ephemerally just because its name can be passed to a script.
