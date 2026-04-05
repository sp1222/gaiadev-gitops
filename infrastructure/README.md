# Infrastructure

This directory contains cluster-wide infrastructure components that serve as the foundation for all GaiaDev applications.

## Directory Structure

- **argocd/** - ArgoCD self-management configurations (ingress routing, middleware)
- **cert-manager/** - SSL/TLS certificate automation using self-signed CA
- **cert-server/** - Custom certificate server for CA distribution
- **kube-system/** - Kubernetes system namespace configurations
- **storage-class/** - Storage class definitions for persistent volumes
- **traefik/** - Ingress controller and middleware definitions

## TLS/SSL Setup

GaiaDev uses **cert-manager** with a self-signed root CA to provide automatic certificate management:

### Certificate Architecture
- **Root CA**: Self-signed, valid for 10 years
- **Wildcard Certificate**: `*.gaiadev`, valid for 90 days with automatic renewal at 60 days
- **ClusterIssuer**: `gaiadev-root-issuer` - used by services to request certificates

### Quick Commands

```bash
# Monitor certificate status
kubectl get certificate -n cert-manager -w

# View certificate details
kubectl describe certificate -n cert-manager gaiadev-wildcard-cert

# Extract CA certificate for device installation
kubectl get secret gaiadev-root -n cert-manager -o jsonpath='{.data.tls\.crt}' | base64 -d > gaiadev-ca.crt

# Test HTTPS endpoint
curl -v https://argocd.gaiadev
```

### Certificate Renewal

Certificates are automatically renewed by cert-manager:
- Renewal begins 30 days before expiry
- Check monthly with: `kubectl get certificate -A`
- No manual intervention required

### Adding TLS to New Services

Services can reference the wildcard certificate directly or request individual certificates:

```yaml
# Use wildcard certificate
tls:
  secretName: gaiadev-wildcard-tls-<version>

# Or let cert-manager create an individual certificate
annotations:
  cert-manager.io/cluster-issuer: gaiadev-root-issuer
```

### Device Trust Setup

After extracting the CA certificate, trust it on your devices:
- **Linux**: `sudo cp gaiadev-ca.crt /usr/local/share/ca-certificates/ && sudo update-ca-certificates`
- **macOS**: `sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain gaiadev-ca.crt`
- **Windows**: `certmgr.msc` → Trusted Root Certification Authorities → Import
- **Firefox**: Preferences → Privacy & Security → Certificates → Authorities tab → Import

## Image Version Management

See [management/README.md](../management/README.md) for details on centralized version management using `management/versions.yaml` and Renovate automation.

## Component Overview

### ArgoCD
Manages self-sync, ingress routing, and middleware for the ArgoCD UI itself.

### Traefik
Kubernetes ingress controller handling HTTP/HTTPS routing and TLS termination.

### Cert-Manager
Automatically provisions and renews certificates for all services in the cluster.

### Storage Classes
Defines persistent volume provisioning (local storage and NFS options).

### Sealed Secrets
Provides GitOps-safe encrypted secrets for sensitive configuration data.
