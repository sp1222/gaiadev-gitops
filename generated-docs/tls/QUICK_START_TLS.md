# Quick Start: TLS Setup for GaiaDev Homelab

## Files Created

### Infrastructure (Cluster-wide TLS setup)
```
infrastructure/cert-manager/
├── 00-namespace.yaml           # cert-manager namespace
├── 00-selfsigned-issuer.yaml   # Bootstrap self-signed issuer + root CA cert
├── 01-ca-issuer.yaml           # ClusterIssuer using root CA
├── 02-wildcard-cert.yaml       # *.gaiadev wildcard certificate
├── kustomization.yaml          # Kustomize aggregation
└── README.md                    # Detailed documentation
```

### Management (ArgoCD Applications)
```
management/
├── cert-manager-app.yaml       # Helm deployment of cert-manager
└── cert-manager-config-app.yaml # ArgoCD app for cert-manager configs
```

### Apps (Updated)
```
apps/argocd/
└── ingressroute.yaml           # Updated to use cert-manager TLS
```

### Root Level
```
├── TLS_SETUP_GUIDE.md          # Comprehensive setup and deployment guide
└── export-ca-cert.sh           # Script to extract CA cert for distribution
```

## Quick Deployment

1. **Push your changes:**
   ```bash
   cd /home/stephen/dev/gaiadev-gitops
   git add .
   git commit -m "Add cert-manager with self-signed CA and wildcard certificate"
   git push
   ```

2. **Sync ArgoCD:**
   - Via UI: Click "Sync" on root-app
   - Via CLI: `argocd app sync cert-manager`

3. **Wait for bootstrap:**
   ```bash
   kubectl get certificate -n cert-manager -w
   ```
   Wait until both certificates show `Ready: True`

4. **Extract CA certificate:**
   ```bash
   ./export-ca-cert.sh
   ```

5. **Trust the CA on your devices** (see TLS_SETUP_GUIDE.md for per-platform instructions)

## What You Get

✅ **Self-signed root CA** (10-year validity)  
✅ **Wildcard certificate** for `*.gaiadev` (90-day validity, auto-renewed)  
✅ **Automatic renewal** via cert-manager (30-day renewal window)  
✅ **Zero-warning access** after trusting the CA on your devices  
✅ **Simple IngressRoute setup** for future services  

## Key Timeframes

- **Root CA**: Expires in 10 years
- **Wildcard Cert**: Expires in 90 days, auto-renewed at 60 days
- **Renewal Check**: Monthly `kubectl get certificate -A`

## Next: Deploy Other Services

For any new service, create an IngressRoute with:

```yaml
apiVersion: traefik.io/v1alpha1
kind: IngressRoute
metadata:
  name: my-service-ir
  namespace: default
  annotations:
    cert-manager.io/cluster-issuer: gaiadev-ca-issuer
spec:
  entryPoints:
    - websecure
  routes:
    - match: Host(`myservice.gaiadev`)
      kind: Rule
      services:
        - name: my-service
          port: 80
  tls:
    secretName: my-service-tls-cert
    certResolver: gaiadev-ca-issuer
```

Or use the pre-created wildcard: `secretName: {{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }}`

## Troubleshooting

See **TLS_SETUP_GUIDE.md** for comprehensive troubleshooting and monitoring commands.

## Reference Files

- **TLS_SETUP_GUIDE.md** - Complete deployment and troubleshooting guide
- **infrastructure/cert-manager/README.md** - Technical details and platform-specific CA installation
- **export-ca-cert.sh** - Automated certificate extraction script
