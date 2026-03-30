# GaiaDev-GitOps

This project contains the gitops files for the GaiaDev server.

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
├── generated-docs/                     # Helpful documentation
│
├── scripts/                            # Supporting shell scrips
│
└── test-scripts/                       # Ensure new state is solid
```

## 🔐 TLS/SSL Setup

Gaiadev now has self-signed TLS certificates configured! 

**Quick Links:**
- 📖 [Quick Start Guide](generated-docs/tls/QUICK_START_TLS.md) - Get TLS running in 5 minutes
- 📋 [Complete Setup Guide](generated-docs/tls/TLS_SETUP_GUIDE.md) - Detailed deployment & troubleshooting
- 🏗️ [Architecture Overview](generated-docs/tls/TLS_ARCHITECTURE.md) - How TLS is organized

**Key Features:**
- ✅ Self-signed root CA (10-year validity)
- ✅ Wildcard certificate for `*.gaiadev` (90-day validity, auto-renewed)
- ✅ Zero-warning HTTPS access after trusting the CA
- ✅ Automatic certificate management via cert-manager

### Getting Started with TLS

New to the TLS setup? Follow these steps:

1. **Read the Quick Start**: [QUICK_START_TLS.md](generated-docs/tls/QUICK_START_TLS.md) (5 min read)
2. **Deploy with Git**: Push changes and let ArgoCD sync
3. **Trust the CA**: Export and add the certificate to your devices
4. **Enjoy HTTPS**: Access `https://argocd.gaiadev` without warnings!

For detailed instructions on certificate installation per device, see [TLS_SETUP_GUIDE.md](generated-docs/tls/TLS_SETUP_GUIDE.md).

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
