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
- **[Management](management/_README.md)** - ArgoCD Application manifests, version management, and Renovate automation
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
