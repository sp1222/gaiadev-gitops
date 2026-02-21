# Quick Reference - TLS Commands & Info

## One-Line Deployment

```bash
git add . && git commit -m "Add cert-manager TLS" && git push && \
kubectl get certificate -n cert-manager -w
```

## Most Important Commands

```bash
# Watch certificates get created
kubectl get certificate -n cert-manager -w

# Extract CA cert for your devices
./export-ca-cert.sh

# Check everything is ready
kubectl get certificate -A
kubectl get secret -n cert-manager | grep tls

# View cert details
kubectl describe certificate -n cert-manager gaiadev-wildcard-cert

# Test HTTPS
curl -v https://argocd.gaiadev
```

## Certificate Details to Remember

| Name | Value |
|------|-------|
| Root CA Secret | `gaiadev-root` |
| Root CA CN | `gaiadev` |
| Wildcard Cert Secret | `{{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }}` |
| Wildcard Domain | `*.gaiadev` |
| Primary Location | `cert-manager` namespace |
| Traefik Copy Location | `kube-system` namespace |
| Reference Format | `cert-manager/{{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }}` |
| ClusterIssuer | `gaiadev-ca-issuer` |
| Root CA Valid Until | February 15, 2036 |
| Wildcard Valid For | 90 days (auto-renews at 60 days) |

## Certificate Architecture Explained

You have **two copies** of the wildcard certificate (both created automatically):

1. **cert-manager namespace (PRIMARY)** 
   - This is where the certificate is issued
   - IngressRoutes reference it using `cert-manager/{{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }}`

2. **kube-system namespace (SYNC COPY)**
   - Created by cert-manager for Traefik's TLSStore
   - TLSStore doesn't support cross-namespace references, so it needs a local copy
   - Automatically kept in sync with the primary

Both stay synchronized automatically via cert-manager - no manual action needed!

## Adding TLS to a New Service

The wildcard certificate in `cert-manager` namespace is referenced from all other namespaces:

```yaml
apiVersion: traefik.io/v1alpha1
kind: IngressRoute
metadata:
  name: myservice-ir
  namespace: myservice  # Can be any namespace
  annotations:
    cert-manager.io/cluster-issuer: gaiadev-ca-issuer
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
    # Reference the wildcard cert from cert-manager namespace
    # IngressRoutes support cross-namespace secret references
    secretName: cert-manager/{{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }}
    certResolver: gaiadev-ca-issuer
```

**That's it!** All IngressRoutes use the same wildcard certificate automatically.

## Platform-Specific CA Installation

### Linux (Ubuntu/Debian)
```bash
sudo cp gaiadev-ca.crt /usr/local/share/ca-certificates/
sudo update-ca-certificates
# Restart your browser
```

### macOS
```bash
sudo security add-trusted-cert -d -r trustRoot -k \
  /Library/Keychains/System.keychain gaiadev-ca.crt
```

Or drag-and-drop into Keychain Access and set to "Always Trust"

### Windows (PowerShell as Admin)
```powershell
Import-Certificate -FilePath gaiadev-ca.crt \
  -CertStoreLocation "Cert:\LocalMachine\Root"
```

### Firefox (any platform)
Preferences → Privacy & Security → Certificates → Authorities → Import

## Troubleshooting Quick Commands

```bash
# Is cert-manager running?
kubectl get pods -n cert-manager

# What's the status?
kubectl describe clusterissuer gaiadev-ca-issuer

# Why isn't a cert being created?
kubectl describe certificate -n cert-manager gaiadev-wildcard-cert

# Check the logs
kubectl logs -n cert-manager -l app=cert-manager --tail=50

# Does the secret exist?
kubectl get secret -n cert-manager gaiadev-root

# What certificates exist?
kubectl get certificate -A

# When do they expire?
kubectl get certificate -A -o wide

# Watch renewal happen
kubectl get certificate -A -w

# Check if Traefik can see it
kubectl get secret -n cert-manager {{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }} -o yaml
```

## Testing

```bash
# Show certificate info
echo | openssl s_client -servername argocd.gaiadev -connect gaiadev:443 2>/dev/null | \
  openssl x509 -noout -dates -subject

# Show full certificate
curl -v https://argocd.gaiadev 2>&1 | grep -A20 "certificate"

# Check if CA is trusted (after installation)
curl --cacert gaiadev-ca.crt https://argocd.gaiadev
```

## File Locations

All TLS files are in these locations:

```
infrastructure/cert-manager/          # Kubernetes manifests
management/cert-manager-*.yaml        # ArgoCD Applications
apps/argocd/ingressroute.yaml        # Example (with TLS enabled)
QUICK_START_TLS.md                   # Quick overview
TLS_SETUP_GUIDE.md                   # Detailed guide
TLS_ARCHITECTURE.md                  # Architecture diagrams
export-ca-cert.sh                    # Extraction script
```

## Timeline

```
After git push:
0-1 min:  ArgoCD syncs
1-2 min:  cert-manager starts
2-3 min:  Root CA created, Wildcard cert created
3+ min:   Ready to use!
```

## What Happens on Renewal

cert-manager automatically:
1. Detects certificate expiring in 30 days
2. Creates new certificate from ClusterIssuer
3. Updates the secret
4. Traefik picks up the new cert automatically
5. No downtime, no manual action needed!

## Support Files

For detailed info, see:

1. **[QUICK_START_TLS.md](QUICK_START_TLS.md)** - 5-minute overview
2. **[TLS_SETUP_GUIDE.md](TLS_SETUP_GUIDE.md)** - Complete guide with all platforms
3. **[TLS_ARCHITECTURE.md](TLS_ARCHITECTURE.md)** - Visual diagrams
4. **[SETUP_COMPLETE.md](SETUP_COMPLETE.md)** - Full summary
5. **[infrastructure/cert-manager/README.md](infrastructure/cert-manager/README.md)** - Technical details

## Secrets Reference

```bash
# View root CA certificate
kubectl get secret gaiadev-root -n cert-manager \
  -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -text -noout

# View wildcard certificate
kubectl get secret {{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }} -n cert-manager \
  -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -text -noout

# Verify they match (all should be true)
kubectl get secret gaiadev-root -n cert-manager -o jsonpath='{.data.tls\.crt}' > /tmp/ca.crt
kubectl get secret {{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }} -n cert-manager \
  -o jsonpath='{.data.ca\.crt}' | base64 -d > /tmp/chain.crt
diff /tmp/ca.crt /tmp/chain.crt
```

## Common Issues

| Issue | Solution |
|-------|----------|
| Cert not being created | Check cert-manager pods running: `kubectl get pods -n cert-manager` |
| ClusterIssuer not ready | Bootstrap cert may not be done: `kubectl get cert -n cert-manager` |
| Traefik not using cert | Verify IngressRoute has annotation and TLS block |
| Browser still warning | Make sure CA is in trusted roots on your device |
| Can't export CA cert | Wait for bootstrap: `kubectl get cert -n cert-manager -w` |

---

**Created:** February 15, 2026  
**For:** gaiadev homelab TLS  
**Valid Until:** February 15, 2036 (Root CA)
