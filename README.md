# GaiaDev-GitOps

This project contains the gitops files for the GaiaDev server.

## Project Structure

The project structure, subject to change.

/
├── bootstrap/               # Manual "seed" files (Apply these once by hand)
│   └── root.yaml            # The "Application" that tells ArgoCD to watch this repo
│
├── management/              # Only contains "Application" manifests
│   ├── argocd-app.yaml      # Points to apps/argocd
│   └── traefik-app.yaml     # Points to infrastructure/traefik (example)
│
├── infrastructure/          # Cluster-wide services (The "Plumbing")
│   ├── traefik/             # Traefik configuration/middlewares
│   ├── cert-manager/        # For automatic SSL certificates
│   └── sealed-secrets/      # For encrypting secrets in Git
│
├── apps/                    # Your actual workloads (The "Furniture")
│   ├── argocd/              # ArgoCD self-management configs
│   │   ├── ingressroute.yaml
│   │   └── middleware.yaml
│   ├── home-assistant/
│   └── plex/
│
└── tenants/                 # Optional: If you have different "environments"
