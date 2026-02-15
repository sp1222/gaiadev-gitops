#!/bin/bash
# Script to extract and distribute the gaiadev root CA certificate
# Usage: ./export-ca-cert.sh [output-directory]

set -e

OUTPUT_DIR="${1:-.}"
CERT_FILE="$OUTPUT_DIR/gaiadev-ca.crt"
CERT_PEM_FILE="$OUTPUT_DIR/gaiadev-ca.pem"

echo "🔐 Extracting gaiadev root CA certificate..."

# Check if cert-manager is installed
if ! kubectl get namespace cert-manager &>/dev/null; then
    echo "❌ Error: cert-manager namespace not found"
    echo "   Please deploy cert-manager first"
    exit 1
fi

# Check if the CA secret exists
if ! kubectl get secret gaiadev-root -n cert-manager &>/dev/null; then
    echo "❌ Error: gaiadev-root secret not found in cert-manager namespace"
    echo "   The bootstrap certificate may still be pending. Check with:"
    echo "   kubectl get certificate -n cert-manager"
    exit 1
fi

# Extract the certificate
kubectl get secret gaiadev-root -n cert-manager -o jsonpath='{.data.tls\.crt}' | base64 -d > "$CERT_FILE"

# Create a copy as .pem (same format, different extension for compatibility)
cp "$CERT_FILE" "$CERT_PEM_FILE"

echo "✅ Certificate extracted successfully!"
echo ""
echo "📁 Certificates saved to:"
echo "   - $CERT_FILE"
echo "   - $CERT_PEM_FILE"
echo ""

# Show certificate details
echo "📋 Certificate Details:"
openssl x509 -in "$CERT_FILE" -text -noout | grep -E "Subject:|Issuer:|Not Before|Not After" | sed 's/^/   /'

echo ""
echo "📖 Installation Instructions:"
echo ""
echo "Linux (Ubuntu/Debian):"
echo "  sudo cp $CERT_FILE /usr/local/share/ca-certificates/"
echo "  sudo update-ca-certificates"
echo ""
echo "macOS:"
echo "  sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain $CERT_FILE"
echo ""
echo "Windows (PowerShell as Admin):"
echo "  Import-Certificate -FilePath $CERT_FILE -CertStoreLocation \"Cert:\\LocalMachine\\Root\""
echo ""
echo "Firefox:"
echo "  Preferences → Privacy & Security → Certificates → View Certificates → Authorities → Import"
echo ""

echo "See TLS_SETUP_GUIDE.md for detailed instructions for all platforms."
