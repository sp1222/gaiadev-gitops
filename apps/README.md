# Applications

This directory contains workload applications deployed to the GaiaDev cluster via GitOps.

Each subdirectory represents a distinct application, containing Helm Chart definitions and Kubernetes manifests for deployment through ArgoCD.

## Sealed Secrets

Use `kubeseal` to encrypt kubernetes secrets.

When working on a new client, ensure you install the version that matches what is on gaiadev.

```sh
export KUBESEAL_VERSION=version
curl -OL "https://github.com/bitnami-labs/sealed-secrets/releases/download/v${KUBESEAL_VERSION}/kubeseal-${KUBESEAL_VERSION}-linux-amd64.tar.gz"

tar -xvzf kubeseal-${KUBESEAL_VERSION}-linux-amd64.tar.gz kubeseal
sudo install -m 755 kubeseal /usr/local/bin/kubeseal
```

Get the `KUBESEAL_VERSION` and `.pem` file from gaiadev.

`kubeseal --cert ../secrets/pub-secret-sealer.pem  < apps/APP/templates/01-secret.yaml > apps/APP/templates/01-sealed-secret.yaml && rm apps/APP/templates/01-secret.yaml`

And remove the secret that has been sealed from the project.
