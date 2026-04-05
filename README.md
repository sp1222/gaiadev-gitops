# GaiaDev-GitOps

This project contains the gitops files for the GaiaDev server.

## 📖 Documentation

Quick links to key documentation:

- **[Bootstrap](bootstrap/README.md)** - Manual seed files and ArgoCD bootstrap process
- **[Infrastructure](infrastructure/README.md)** - Cluster-wide services, TLS setup, and architecture
  - [Cert-Manager](infrastructure/cert-manager/README.md) - Certificate automation configuration
  - [Traefik](infrastructure/traefik/README.md) - Ingress controller setup
  - [ArgoCD](infrastructure/argocd/README.md) - ArgoCD self-management
  - [Storage Classes](infrastructure/storage-class/README.md) - Persistent volume provisioning
- **[Management](management/README.md)** - ArgoCD Application manifests, version management, and Renovate automation
- **[Applications](apps/README.md)** - Workload applications deployed to the cluster
- **[Server Scripts](server/scripts/README.md)** - Backup and network automation scripts
- **[GitHub Workflows](.github/workflows/README.md)** - CI/CD pipeline documentation

## Project Structure

The project structure, subject to change.

```
/
├── bootstrap/                          # Manual "seed" files (Apply once by hand)
│   └── root-app.yaml                   # The "App-of-Apps" parent manifest
│
├── management/                         # "Application" manifests only
│   ├── argocd-app.yaml                 # Points to apps/argocd
│   ├── cert-manager-app.yaml           # Helm: cert-manager installation
│   └── cert-manager-config-app.yaml    # CA & certs configuration
│
├── infrastructure/                     # Cluster-wide services ("The Plumbing")
│   ├── argocd/                         # Self-management configs
│   │   ├── ingressroute.yaml
│   │   └── headers.middleware.yaml
│   ├── traefik/                        # Ingress & Middlewares
│   ├── cert-manager/                   # SSL/TLS automation with self-signed CA
│   └── sealed-secrets/                 # GitOps-safe encrypted secrets
│
├── apps/                               # Actual workloads ("The Furniture")
│   ├── home-assistant/
│   └── plex/
│   └── vaultwarden/
│
├── scripts/                            # Supporting shell scripts
│
└── test-scripts/                       # Ensure new state is solid
```

## 🔐 TLS/SSL Setup

Gaiadev uses **cert-manager** with a self-signed root CA for automatic certificate management.

**Key Features:**
- ✅ Self-signed root CA (10-year validity)
- ✅ Wildcard certificate for `*.gaiadev` (90-day validity, auto-renewed)
- ✅ Zero-warning HTTPS access after trusting the CA
- ✅ Automatic certificate renewal via cert-manager

**Getting Started:**
1. See [infrastructure/README.md](infrastructure/README.md#tlsssl-setup) for overview and quick commands
2. See [infrastructure/cert-manager/README.md](infrastructure/cert-manager/README.md) for cert-manager architecture details
3. Check [management/VERSION_MANAGEMENT.md](management/VERSION_MANAGEMENT.md) for image version management

To trust the CA certificate on your devices:
- **Linux**: `sudo cp gaiadev-ca.crt /usr/local/share/ca-certificates/ && sudo update-ca-certificates`
- **macOS**: `sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain gaiadev-ca.crt`
- **Windows**: `certmgr.msc` → Trusted Root Certification Authorities → Import
- **Firefox**: Preferences → Privacy & Security → Certificates → Authorities → Import

## Sealed Secrets

Use `kubeseal` to encrypt kubernetes secrets.

When working on a new client, ensure you install the version that matches what is on gaiadev.

```sh
export KUBESEAL_VERSION=version
curl -OL "https://github.com/bitnami-labs/sealed-secrets/releases/download/v${KUBESEAL_VERSION}/kubeseal-${KUBESEAL_VERSION}-linux-amd64.tar.gz"

tar -xvzf kubeseal-${KUBESEAL_VERSION}-linux-amd64.tar.gz kubeseal
sudo install -m 755 kubeseal /usr/local/bin/kubeseal
```

Get the `.pem` file from gaiadev.

`kubeseal --cert ../secrets/pub-secret-sealer.pem  < apps/immich/templates/01-secret.yaml > apps/immich/templates/01-sealed-secret.yaml`

And remove the secret that has been sealed from the project.
