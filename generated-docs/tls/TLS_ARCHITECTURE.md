# GaiaDev TLS Architecture

## Certificate Chain

```
┌─────────────────────────────────────────────────────────┐
│           gaiadev Root CA (Self-Signed)                 │
│    CN: gaiadev                                          │
│    Valid: 10 years                                      │
│    Secret: gaiadev-root (in cert-manager namespace)     │
└────────────────────┬────────────────────────────────────┘
                     │
         Issued by ClusterIssuer
                     │
        ┌────────────┴────────────┬──────────────┐
        │                         │              │
        ▼                         ▼              ▼
  ┌──────────────┐    ┌─────────────────┐  ┌──────────────┐
  │ argocd.gaiadev  │    │ *.gaiadev       │  │ Other Services │
  │   (individual)  │    │  (wildcard)     │  │  (individual)  │
  │ Secret: argocd- │    │ Secret: gaiadev-│  │ Secret: other- │
  │  tls-cert      │    │  wildcard-tls   │  │  tls-cert     │
  └──────────────┘    └─────────────────┘  └──────────────┘
```

## Deployment Flow (GitOps)

```
┌─────────────────────────────┐
│     Git Repository          │
│  (gaiadev-gitops)           │
└──────────────┬──────────────┘
               │
               ▼
        ┌──────────────┐
        │  Argo CD     │
        │  (monitoring)│
        └──────┬───────┘
               │
        ┌──────┴──────┐
        ▼             ▼
    ┌────────┐   ┌──────────────────┐
    │ Root   │   │ Management Apps  │
    │ App    │   │  - cert-manager- │
    │        │   │    app.yaml      │
    └───┬────┘   │  - cert-manager- │
        │        │    config-app    │
        │        └────────┬─────────┘
        └────────┬────────┘
                 │
        ┌────────▼──────────┐
        │ Cluster           │
        │                   │
        │ cert-manager NS   │
        │ ├─ Bootstrap      │
        │ ├─ Root CA        │
        │ ├─ Wildcard Cert  │
        │ └─ ClusterIssuer  │
        │                   │
        │ argocd NS         │
        │ ├─ Traefik        │
        │ └─ ArgoCD Server  │
        │    (uses cert)    │
        │                   │
        │ kube-system       │
        │ └─ Traefik        │
        │    (TLS terminator│
        └───────────────────┘
```

## Component Responsibilities

### cert-manager
- **Bootstrap Phase**: Creates self-signed root CA
- **Ongoing**: Issues certificates, monitors expiry, auto-renews

### ClusterIssuer (gaiadev-ca-issuer)
- References the root CA secret
- Signs all requested certificates
- Used by services via cert-manager annotations

### Certificates
1. **Root CA** (bootstrap)
   - Type: Self-signed
   - Duration: 10 years
   - Secret: `gaiadev-root`
   - Used by: ClusterIssuer

2. **Wildcard** (primary)
   - Type: CA-signed
   - Domain: `*.gaiadev`
   - Duration: 90 days
   - Renewal: 30 days before expiry
   - Secret: `{{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }}`
   - Used by: All services by default

3. **Individual Certs** (optional)
   - Type: CA-signed
   - Created per-service if needed
   - Duration: 90 days (configurable)
   - Renewal: Automatic

### Traefik
- **TLS Termination**: Handles HTTPS connections
- **Certificate Source**: Kubernetes Secrets
- **Default Cert**: Can use `{{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }}`

## Trust Chain for Users

```
┌──────────────────────────────────────────┐
│  Browser/Device                          │
│  ┌────────────────────────────────────┐  │
│  │ Trusted CAs (Certificate Store)    │  │
│  │ - System CA Store                  │  │
│  │ - Custom: gaiadev-ca.crt (added)  │  │
│  └────────────────────────────────────┘  │
└──────────────────────────────────────────┘
                  │
                  │ Validation
                  │
    ┌─────────────▼──────────────┐
    │ https://argocd.gaiadev     │
    │ Certificate: *.gaiadev     │
    │ Issuer: gaiadev CA         │
    │ Status: ✅ TRUSTED         │
    └────────────────────────────┘
```

## Key Files Reference

| File | Purpose | Updates |
|------|---------|---------|
| `00-namespace.yaml` | Creates cert-manager namespace | None needed |
| `00-selfsigned-issuer.yaml` | Bootstrap CA creation | Edit `commonName` if hostname changes |
| `01-ca-issuer.yaml` | Root CA issuer | Usually static |
| `02-wildcard-cert.yaml` | Main certificate for all services | Edit `dnsNames` if adding new domains |
| `management/cert-manager-app.yaml` | Helm deployment of cert-manager | Update chart version as needed |
| `management/cert-manager-config-app.yaml` | Manifests in this folder | Dependency management |
| `apps/argocd/ingressroute.yaml` | ArgoCD ingress with TLS | Example for other services |

## Monitoring the TLS Stack

```bash
# Check cert-manager installation
kubectl get pods -n cert-manager

# Check certificates
kubectl get certificate -A

# Check secrets (where actual certs are stored)
kubectl get secret -n cert-manager | grep tls

# Watch certificate renewal
kubectl get certificate -A -w

# Check ClusterIssuer status
kubectl describe clusterissuer gaiadev-ca-issuer

# View certificate details
kubectl describe certificate -n cert-manager gaiadev-wildcard-cert
```

## Renewal Timeline

```
Day 1          Day 60         Day 90
│              │              │
├──────────────┼──────────────┤
│              │ RENEWAL      │ EXPIRY
│              │ STARTS       │
│              ▼              ▼
Certificate    Auto-renewal   New cert active
Created        Process        (seamless)
               takes 1-2 days
```

**No action required** - cert-manager handles everything automatically!

## Security Considerations

1. **Root CA Secret**: Only stored in cert-manager namespace, protected by RBAC
2. **Certificate Secrets**: Created per-service, accessible only to Traefik/services that need them
3. **Device Trust**: Explicitly add CA cert to devices - you control trust
4. **No External CA**: Completely self-contained, no internet calls needed
5. **Git Storage**: All configs in Git (except secrets are encrypted by Kubernetes)

## Adding New Services

When deploying `myservice.gaiadev`:

```yaml
apiVersion: traefik.io/v1alpha1
kind: IngressRoute
metadata:
  name: myservice-ir
  namespace: default
  annotations:
    cert-manager.io/cluster-issuer: gaiadev-ca-issuer  # ← Add this
spec:
  entryPoints:
    - websecure
  routes:
    - match: Host(`myservice.gaiadev`)
      kind: Rule
      services:
        - name: myservice
          port: 80
  tls:
    secretName: myservice-tls              # ← Add this
    certResolver: gaiadev-ca-issuer        # ← Add this
```

That's it! Cert-manager automatically creates and manages the certificate.

---

**Last Updated**: February 15, 2026  
**Cert-Manager Version**: v1.14.0+ (check GitHub for latest)  
**Root CA Expiry**: February 15, 2036  
**Wildcard Cert Auto-Renewal**: Every 60 days
