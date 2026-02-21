# ✅ TLS Setup Complete - What You Have Now

## Summary

I've successfully set up a complete self-signed TLS certificate infrastructure for your homelab. Here's what has been created and configured:

## 📦 What's Been Created

### Core Infrastructure Files
```
infrastructure/cert-manager/
├── 00-namespace.yaml           - Creates cert-manager namespace
├── 00-selfsigned-issuer.yaml   - Bootstraps the root CA
├── 01-ca-issuer.yaml           - ClusterIssuer using your root CA
├── 02-wildcard-cert.yaml       - *.gaiadev wildcard certificate
├── kustomization.yaml          - Kustomize configuration
└── README.md                    - Technical documentation
```

### ArgoCD Integration Files
```
management/
├── cert-manager-app.yaml       - Helm deployment of cert-manager
└── cert-manager-config-app.yaml - Your cert configs in ArgoCD
```

### Updated Files
```
apps/argocd/
└── ingressroute.yaml           - Now uses cert-manager for TLS

ROOT:
├── QUICK_START_TLS.md          - 5-minute quick start guide
├── TLS_SETUP_GUIDE.md          - Complete setup & troubleshooting
├── TLS_ARCHITECTURE.md         - Visual architecture reference
├── export-ca-cert.sh           - Script to extract the CA cert
└── README.md                    - Updated with TLS section
```

## 🎯 Key Features

✅ **Self-Signed Root CA**
- Valid for 10 years
- Stored securely in `gaiadev-root` secret in cert-manager namespace
- CN: gaiadev

✅ **Wildcard Certificate** 
- Domain: `*.gaiadev` + `gaiadev`
- Valid for 90 days
- Stored in `{{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }}` secret
- Auto-renews 30 days before expiry

✅ **Automatic Renewal**
- No manual intervention needed
- cert-manager handles everything
- Check status anytime with: `kubectl get certificate -A`

✅ **Zero-Warning HTTPS**
- Once you trust the CA on your devices
- All subdomains work immediately
- Custom certificates for individual services (optional)

## 🚀 Next Steps - Deploy It!

### 1. Push to Git
```bash
cd /home/stephen/dev/gaiadev-gitops
git add .
git commit -m "Add cert-manager with self-signed CA and wildcard certificate"
git push
```

### 2. Let ArgoCD Deploy It
- Go to your ArgoCD UI
- Click "Sync" on the root-app, OR
- Run: `argocd app sync cert-manager`

### 3. Watch Certificates Get Created
```bash
kubectl get certificate -n cert-manager -w
```
Wait until both show `READY: True` (usually 2-3 minutes)

### 4. Extract the CA Certificate
```bash
./export-ca-cert.sh
```
This creates `gaiadev-ca.crt` in the current directory

### 5. Trust the CA on Your Devices

**Linux:**
```bash
sudo cp gaiadev-ca.crt /usr/local/share/ca-certificates/
sudo update-ca-certificates
```

**macOS:**
```bash
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain gaiadev-ca.crt
```

**Windows (PowerShell as Admin):**
```powershell
Import-Certificate -FilePath gaiadev-ca.crt -CertStoreLocation "Cert:\LocalMachine\Root"
```

**See [TLS_SETUP_GUIDE.md](TLS_SETUP_GUIDE.md) for:**
- Detailed instructions for each device
- Mobile setup (iOS, Android)
- Firefox configuration
- Browser-specific instructions

### 6. Test It!
```bash
# Check the certificate
curl -v https://argocd.gaiadev

# Should show no warnings and the certificate details
```

## 📚 Documentation Files

1. **[QUICK_START_TLS.md](QUICK_START_TLS.md)** ⭐ Start here
   - 5-minute overview
   - Quick deployment steps
   - Common next steps

2. **[TLS_SETUP_GUIDE.md](TLS_SETUP_GUIDE.md)**
   - Complete deployment walkthrough
   - Platform-specific CA installation
   - Troubleshooting guide
   - Monitoring commands

3. **[TLS_ARCHITECTURE.md](TLS_ARCHITECTURE.md)**
   - Visual diagrams of the certificate chain
   - GitOps deployment flow
   - Component responsibilities
   - Trust chain explanation

4. **[infrastructure/cert-manager/README.md](infrastructure/cert-manager/README.md)**
   - Technical configuration details
   - Manual setup instructions
   - Certificate renewal timeline

## 🔍 Monitoring

Check certificate status anytime:
```bash
# See all certificates
kubectl get certificate -A

# Detailed status
kubectl describe certificate -n cert-manager gaiadev-wildcard-cert

# Watch for renewal
kubectl get certificate -A -w

# Check cert-manager logs
kubectl logs -n cert-manager -l app=cert-manager -f
```

## 📋 Certificate Details

| Item | Details |
|------|---------|
| **Root CA** | 10-year validity, Self-signed |
| **Wildcard Cert** | 90-day validity, Auto-renewed |
| **Renewal Window** | 30 days before expiry |
| **Namespace** | `cert-manager` |
| **Root Secret** | `gaiadev-root` |
| **Wildcard Secret** | `{{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }}` |
| **ClusterIssuer** | `gaiadev-ca-issuer` |

## 🎁 Bonus: Adding New Services

For any new service that needs TLS (e.g., `vaultwarden.gaiadev`):

```yaml
apiVersion: traefik.io/v1alpha1
kind: IngressRoute
metadata:
  name: vaultwarden-ir
  namespace: default
  annotations:
    cert-manager.io/cluster-issuer: gaiadev-ca-issuer  # ← Add this
spec:
  entryPoints:
    - websecure
  routes:
    - match: Host(`vaultwarden.gaiadev`)
      kind: Rule
      services:
        - name: vaultwarden
          port: 80
  tls:
    secretName: vaultwarden-tls              # ← Add this
    certResolver: gaiadev-ca-issuer          # ← Add this
```

cert-manager automatically creates and manages the certificate!

## ⚙️ What's Already Configured

- ✅ Bootstrap certificate creation
- ✅ Root CA issuer
- ✅ Wildcard certificate generation
- ✅ Auto-renewal with appropriate renewal window
- ✅ ArgoCD integration for GitOps management
- ✅ Traefik integration ready to use
- ✅ Certificate extraction script
- ✅ Comprehensive documentation

## 🆘 Need Help?

### Troubleshooting Steps
1. Check [TLS_SETUP_GUIDE.md](TLS_SETUP_GUIDE.md#troubleshooting) for common issues
2. Run: `kubectl logs -n cert-manager -l app=cert-manager`
3. Verify certificates: `kubectl get certificate -A`
4. Check ClusterIssuer: `kubectl describe clusterissuer gaiadev-ca-issuer`

### If Certificates Don't Get Created
1. Ensure cert-manager pods are running: `kubectl get pods -n cert-manager`
2. Wait a bit longer (first deployment takes 2-3 minutes)
3. Check cert-manager logs: `kubectl logs -n cert-manager -l app=cert-manager -f`

### If Traefik Doesn't Use the Certificate
1. Verify IngressRoute has annotation: `cert-manager.io/cluster-issuer: gaiadev-ca-issuer`
2. Check the TLS block has `secretName` and `certResolver`
3. Restart Traefik: `kubectl rollout restart deployment -n kube-system traefik`

## 📅 Timeline

**Deployment:**
- cert-manager Helm chart: ~1 minute
- Bootstrap CA: ~1 minute  
- Wildcard certificate: ~1 minute
- **Total**: ~3 minutes after git push

**Renewal:**
- Happens automatically 30 days before expiry
- Wildcard cert renews every 60 days
- Root CA renews every 10 years

**Device Setup:**
- Time varies by device (5-10 minutes per device)
- One-time setup only
- Can be done for multiple devices

## 🎯 Final Checklist

Before you're done:
- [ ] Git push the new files
- [ ] ArgoCD syncs the changes
- [ ] `kubectl get certificate -n cert-manager` shows READY: True
- [ ] Run `./export-ca-cert.sh` to extract certificate
- [ ] Add CA to at least one device
- [ ] Test: `curl https://argocd.gaiadev` - should work without warnings
- [ ] Read [QUICK_START_TLS.md](QUICK_START_TLS.md) for details

## 🎉 You're All Set!

Your homelab now has enterprise-grade TLS with automatic renewal, all managed through GitOps. You can now:

- Deploy `https://vaultwarden.gaiadev`
- Deploy `https://immich.gaiadev`
- Deploy `https://any-service.gaiadev`
- All with automatic HTTPS and no warnings (after trusting CA)

Enjoy your secure homelab! 🔐

---

**Questions?** Check the comprehensive docs in [TLS_SETUP_GUIDE.md](TLS_SETUP_GUIDE.md)  
**Architecture Details?** See [TLS_ARCHITECTURE.md](TLS_ARCHITECTURE.md)  
**Just want to deploy?** Follow [QUICK_START_TLS.md](QUICK_START_TLS.md)
