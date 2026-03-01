# Cert-Manager Configuration

This directory contains the cert-manager setup for your homelab, including:

1. **00-namespace.yaml** - Creates the cert-manager namespace
2. **00-selfsigned-issuer.yaml** - Initial issuer to create the root CA
3. **01-ca-issuer.yaml** - The CA-based ClusterIssuer that issues certificates
4. **02-wildcard-cert.yaml** - The wildcard certificate for *.gaiadev (created once, referenced everywhere)

## Certificate Architecture

The wildcard certificate is created in **two places** (required due to Traefik's TLSStore limitation):

```text
cert-manager namespace (PRIMARY):
  └─ {{ printf "gaiadev-wildcard-tls-%s" .Values.certManager.wildcardCert.version }} 
     ↑
     ├─ Referenced by IngressRoutes using: cert-manager/{{ printf "gaiadev-wildcard-tls-%s" .Values.certManager.wildcardCert.version }}
     │  (supports cross-namespace references)
     │
     └─ Synced to kube-system by cert-manager

kube-system namespace (SYNC COPY):
  └─ {{ printf "gaiadev-wildcard-tls-%s" .Values.certManager.wildcardCert.version }}
     ↑
     └─ Used by Traefik's TLSStore as default
        (TLSStore doesn't support cross-namespace refs)
```

**Note:** The cert-manager creates and keeps both in sync automatically. You only need to manage the one in cert-manager; the kube-system copy updates automatically.

## Setup Instructions

1. First, check if cert-manager is already installed:
   ```bash
   kubectl get deployment -n cert-manager
   ```

2. If not installed, add the Helm repository and install:
   ```bash
   helm repo add jetstack https://charts.jetstack.io
   helm repo update
   helm install cert-manager jetstack/cert-manager \
     --namespace cert-manager \
     --create-namespace \
     --set installCRDs=true
   ```

3. Apply the cert-manager configuration in this order:
   ```bash
   kubectl apply -f 00-namespace.yaml
   kubectl apply -f 00-selfsigned-issuer.yaml
   
   # Wait for the CA secret to be created (watch for gaiadev-root secret)
   kubectl wait --for=condition=Ready certificate/gaiadev-root-cert \
     -n cert-manager --timeout=300s
   
   kubectl apply -f 01-ca-issuer.yaml
   kubectl apply -f 02-wildcard-cert.yaml
   ```

4. Once the wildcard certificate is ready, your IngressRoutes can reference it from any namespace.

## Certificate Details

- **Root CA**: gaiadev-ca (10-year validity)
- **Wildcard Certificate**: *.gaiadev (90-day validity, auto-renewed 30 days before expiry)
- **Location**: `cert-manager` namespace  
- **Reference Format**: `cert-manager/{{ printf "gaiadev-wildcard-tls-%s" .Values.certManager.wildcardCert.version }}` (from any IngressRoute in any namespace)
- **Auto-Renewal**: Enabled via cert-manager with 30-day renewal window

## How to Use in IngressRoutes

In any namespace, reference the certificate like this:

```yaml
tls:
  secretName: cert-manager/{{ printf "gaiadev-wildcard-tls-%s" .Values.certManager.wildcardCert.version }}
  certResolver: gaiadev-root-issuer
```

## CA Renewal (Every 10 Years)

**When:** February 2036 (10 years from initial setup)

**What to do:**
```bash
# 1. Delete the old CA secret
kubectl delete secret gaiadev-root -n cert-manager

# 2. Re-apply the bootstrap issuer (creates new CA)
kubectl apply -f 00-selfsigned-issuer.yaml

# 3. Wait for new CA to be created (~2 minutes)
kubectl wait --for=condition=Ready certificate/gaiadev-root-cert -n cert-manager --timeout=300s

# 4. Re-apply the issuer and certificate files
kubectl apply -f 01-ca-issuer.yaml
kubectl apply -f 02-wildcard-cert.yaml

# 5. Extract and re-distribute new CA certificate to all your devices
../../../export-ca-cert.sh
```

**That's it!** All your certificates automatically get reissued with the new CA.

---

## Certificate Distribution

To add the CA certificate to your devices and eliminate browser warnings:

1. Export the CA certificate:
   ```bash
   kubectl get secret gaiadev-root -n cert-manager -o jsonpath='{.data.tls\.crt}' | base64 -d > gaiadev-ca.crt
   ```

2. On **Linux**:
   ```bash
   sudo cp gaiadev-ca.crt /usr/local/share/ca-certificates/
   sudo update-ca-certificates
   ```
   Additionally, some cleanup and resetting also needs to be done on the client using `certutil`
   ```bash
   # Delete the old root ca from the chrome DB using certutil.
   certutil -D -n "Gaiadev Root CA" -d sql:$HOME/.pki/nssdb 2>/dev/null
   # Verify the old root ca is deleted.
   certutil -L -d sql:$HOME/.pki/nssdb | grep -i gaia
   # Add the updated root ca into the chrome DB.
   certutil -A -n "Gaiadev Root CA" \s
   -t "CT,," \
   -i /usr/local/share/ca-certificates/gaiadev-root.crt \
   -d sql:$HOME/.pki/nssdb
   # verify the update.
   certutil -L -d sql:$HOME/.pki/nssdb | grep -i gaia
   ```

3. On **macOS**:
   ```bash
   sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain gaiadev-ca.crt
   ```

4. On **Windows** (PowerShell as Admin):
   ```powershell
   Import-Certificate -FilePath gaiadev-ca.crt -CertStoreLocation "Cert:\LocalMachine\Root"
   ```

5. In **Firefox** (if not using system certificates):
   - Go to Preferences → Privacy & Security → Certificates → View Certificates
   - Import the gaiadev-ca.crt file into the Authorities tab
