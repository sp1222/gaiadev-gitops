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

`--source-branch` defaults to the value of `--branch`. Use it when the baseline chart should come from a different revision, such as `main`. The ephemeral values file is loaded by Argo CD from the same revision as the chart, so it must exist on `--source-branch`. Beszel's current chart templates also need to be from this branch; until those changes and its ephemeral values file are merged into `main`, start Beszel with `--source-branch` equal to its feature branch.

For Beszel on its current feature branch, start it with that branch as the source:

```bash
./server/scripts/ephemeral/start-ephemeral.sh \
  --app beszel \
  --branch beszel-ephemeral-templating \
  --source-branch beszel-ephemeral-templating
```

Until the Beszel chart changes are on `main`, this starts the feature revision directly; promoting it will mark the phase as candidate but will not change its revision. After those changes are merged, use `--source-branch main` to test a main baseline and then promote to the feature branch.

## Isolation and storage

- Each environment gets a branch-derived Argo CD Application name, namespace, ingress host, PV name, and PVC name. Optional `--namespace` and `--host` arguments override the derived namespace and host.
- The start script passes the derived PV and PVC names as Helm parameters, so production storage names inherited from chart defaults cannot be reused by an ephemeral environment.
- Argo CD Applications and namespaces use `gaiadev.io/environment` labels: `production` for production and `ephemeral` for temporary environments. These labels support filtering and selection; Kubernetes labels do not define UI colors.
- Charts that support ephemeral deployments provide an app-specific `values-ephemeral.yaml`. Keep the ephemeral storage path separate from the production path in that file.
- The chart, ephemeral values file, and version values are all read from `--source-branch`, avoiding multiple revisions of the same repository in one Argo CD Application.
- Gotify production data uses `/mnt/vol1/nfs/gotify`; its ephemeral data uses `/mnt/vol1/nfs/gotify-ephemeral` on the NFS server.
- Beszel production data uses `/mnt/vol1/nfs/beszel`; its ephemeral data uses `/mnt/vol1/nfs/beszel-ephemeral` on the `gaiadev` node, which must have the directory available.
- The script adds a 48-hour expiry annotation by default. Kubernetes does not enforce this annotation; cleanup is manual.
- Teardown removes the Argo CD Application, namespace, and branch-specific PV. It intentionally leaves application data in the storage directory.

## Supported charts

On this branch, the start, promote, and teardown scripts support **Gotify and Beszel**. Other charts require their own ephemeral values and safe resource, namespace, dependency, secret, and storage configuration before they should be enabled. In particular, do not assume a chart is safe to deploy ephemerally just because its name can be passed to a script.
