# TLS Certificate Setup for GaiaDev HomeLabGuide

This guide walks you through deploying self-signed TLS certificates for your homelab using cert-manager and Traefik.

## Overview

You now have the following components configured:

1. **cert-manager** - Automatically provisions and renews certificates
2. **Self-signed CA** - A root certificate authority valid for 10 years
3. **Wildcard Certificate** - `*.gaiadev` valid for 90 days, auto-renewed 30 days before expiry
4. **Traefik Integration** - Automatically uses the certificate for your IngressRoutes

## Deployment Steps

### Step 1: Update root-app.yaml (if not already done)

Your `bootstrap/root-app.yaml` may need to be updated to include the new cert-manager applications. Ensure it includes both:
- `cert-manager-app.yaml` - The cert-manager Helm deployment
- `cert-manager-config-app.yaml` - The CA and certificate configuration

The root-app already points to the management directory with `recurse: true`, so any files in `management/` will be automatically deployed.

### Step 2: Deploy cert-manager

Push your changes to git and let ArgoCD sync them:

```bash
cd /home/stephen/dev/gaiadev-gitops
git add .
git commit -m "Add cert-manager with self-signed CA and wildcard certificate"
git push
```

Then sync in ArgoCD:

```bash
# Via ArgoCD UI: Click "Sync" on the root-app
# Or via CLI:
argocd app sync cert-manager
```

### Step 3: Wait for Bootstrap Certificates

Monitor the cert-manager namespace for the CA certificate to be created:

```bash
kubectl get certificates -n cert-manager -w
```

You should see:
```
NAME                      READY   SECRET                 AGE
gaiadev-ca-cert           True    gaiadev-root           2m
gaiadev-wildcard-cert     True    {{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }}   1m
```

### Step 4: Update IngressRoutes

For each service you want to protect with TLS, add this annotation and update the TLS block in your IngressRoute:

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
    secretName: my-service-tls  # Each service can have its own secret
    certResolver: gaiadev-ca-issuer
```

**Alternative: Use the wildcard certificate directly**

If you want to use the pre-created wildcard certificate instead of having cert-manager create individual ones:

```yaml
tls:
  secretName: {{ printf "gaiadev-wildcard-tls-%s" (index .Values "cert-manager" "wildcard-cert" "version") }}  # The pre-created wildcard cert
```

### Step 5: Configure Traefik Default Certificate (Optional but Recommended)

To make Traefik use the wildcard certificate by default for all unmatched hosts:

Find your Traefik middleware/configuration and add the default certificate. This typically goes in your Traefik configuration or as a Traefik resource. If you have a Traefik app similar to cert-manager setup, update it.

## Certificate Distribution to Devices

To eliminate browser warnings on your devices, you need to trust the root CA certificate. 

### Export the CA Certificate

```bash
kubectl get secret gaiadev-root -n cert-manager -o jsonpath='{.data.tls\.crt}' | base64 -d > gaiadev-ca.crt
```

### Install on Your Devices

#### Linux
```bash
sudo cp gaiadev-ca.crt /usr/local/share/ca-certificates/
sudo update-ca-certificates
```

**For Ubuntu/Debian, then restart applications or reboot.**

#### macOS
```bash
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain gaiadev-ca.crt
```

Or use the GUI:
1. Open Keychain Access
2. Drag and drop the `gaiadev-ca.crt` file into Keychain Access
3. Find the certificate in the "System Roots" keychain
4. Double-click and set "Trust" to "Always Trust"

#### Windows (PowerShell as Administrator)
```powershell
Import-Certificate -FilePath gaiadev-ca.crt -CertStoreLocation "Cert:\LocalMachine\Root"
```

Or use GUI:
1. Run `certmgr.msc`
2. Navigate to Trusted Root Certification Authorities → Certificates
3. Right-click → All Tasks → Import
4. Select your `gaiadev-ca.crt` file

#### Mobile (iOS/iPadOS)
1. Email the `gaiadev-ca.crt` to yourself or transfer it via AirDrop
2. Open the file → Tap "Install"
3. Go to Settings → General → VPN & Device Management
4. Tap the certificate profile and select "Trust"

#### Mobile (Android)
1. Transfer the certificate to your device
2. Open Settings → Security → Encryption & credentials
3. Tap "Install a certificate"
4. Select the `gaiadev-ca.crt` file
5. Name it and confirm

### Firefox (if using, since it maintains its own cert store)
1. Preferences → Privacy & Security → Certificates → View Certificates
2. Go to Authorities tab
3. Click "Import" and select `gaiadev-ca.crt`
4. Check both checkboxes and confirm

## Monitoring Certificate Status

### Check certificate readiness
```bash
kubectl get certificate -A
kubectl describe certificate -n cert-manager gaiadev-wildcard-cert
```

### Check TLS secrets
```bash
kubectl get secret -n cert-manager | grep tls
```

### Verify cert-manager logs
```bash
kubectl logs -n cert-manager -l app.kubernetes.io/instance=cert-manager -f
```

### Test your certificate
```bash
# Check when certificate expires
echo | openssl s_client -servername argocd.gaiadev -connect gaiadev:443 2>/dev/null | openssl x509 -noout -dates

# Or use curl
curl -v https://argocd.gaiadev 2>&1 | grep -A5 "subject="
```

## Troubleshooting

### Certificate not being issued
1. Check cert-manager is running: `kubectl get pods -n cert-manager`
2. Check ClusterIssuer status: `kubectl describe clusterissuer gaiadev-ca-issuer`
3. Check certificate status: `kubectl describe certificate -n cert-manager gaiadev-wildcard-cert`
4. Check cert-manager logs: `kubectl logs -n cert-manager -l app=cert-manager -f`

### Certificate not being used by Traefik
1. Verify the IngressRoute has the annotation: `cert-manager.io/cluster-issuer: gaiadev-ca-issuer`
2. Verify the TLS block references the correct secret name
3. Check Traefik logs: `kubectl logs -n kube-system -l app=traefik -f`
4. Restart the IngressRoute: `kubectl rollout restart deployment -n argocd argocd-server`

### Getting HSTS errors
This is normal with self-signed certs. Once you've added the CA to your device, the warnings should disappear. You can disable HSTS locally if needed by clearing browser cache/site data for that domain.

## Auto-Renewal Configuration

Certificates are set to renew 30 days before expiry:
- **Wildcard cert**: 90-day validity, renews at 60 days
- **Root CA**: 10-year validity, renews at 9 years 350 days

Cert-manager automatically handles renewal - no action needed from you!

## Next Steps

1. Deploy other services with similar IngressRoute configurations
2. Add the CA certificate to all your devices to eliminate browser warnings
3. Monitor certificate renewal with: `kubectl get certificate -A -w`

## Reference

- [cert-manager Documentation](https://cert-manager.io/docs/)
- [cert-manager Self-Signed Issuer](https://cert-manager.io/docs/configuration/selfsigned/)
- [Traefik TLS Documentation](https://doc.traefik.io/traefik/routing/routers/#tls)
