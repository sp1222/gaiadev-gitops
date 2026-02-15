# GaiaDev-GitOps

This project contains the gitops files for the GaiaDev server.

## Project Structure

The project structure, subject to change.

```
/
├── bootstrap/               # Manual "seed" files (Apply once by hand)
│   └── root.yaml            # The "App-of-Apps" parent manifest
│
├── management/              # "Application" manifests only
│   ├── argocd-app.yaml      # Points to apps/argocd
│   └── traefik-app.yaml     # Points to infrastructure/traefik
│
├── infrastructure/          # Cluster-wide services ("The Plumbing")
│   ├── traefik/             # Ingress & Middlewares
│   ├── cert-manager/        # SSL/TLS automation
│   └── sealed-secrets/      # GitOps-safe encrypted secrets
│
├── apps/                    # Actual workloads ("The Furniture")
│   ├── argocd/              # Self-management configs
│   │   ├── ingressroute.yaml
│   │   └── middleware.yaml
│   ├── home-assistant/
│   └── plex/
│
└── tenants/                 # Optional: Multi-environment/user configs
```
