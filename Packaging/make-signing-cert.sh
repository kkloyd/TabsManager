#!/bin/zsh
# Creates a self-signed code signing certificate, "TabsManager Dev", in your login keychain.
# Run it once. install.sh then signs every build with it, so macOS sees each rebuild as
# the same app and Accessibility and Automation stay granted.
#
# The certificate only exists on this Mac and is used for nothing else. To remove it:
# Keychain Access → login → My Certificates → TabsManager Dev → Delete.
#
# KEYCHAIN=/path/to/other.keychain-db overrides the keychain (used for testing).
set -euo pipefail

NAME="TabsManager Dev"
KEYCHAIN="${KEYCHAIN:-$HOME/Library/Keychains/login.keychain-db}"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "\"$NAME\" already exists in $KEYCHAIN. Nothing to do."
  exit 0
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cat > "$WORK/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF

# /usr/bin/openssl is LibreSSL, whose .p12 files the macOS keychain can import.
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -sha256 \
  -config "$WORK/cert.cnf" -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
P12_PASSWORD=$(/usr/bin/openssl rand -hex 16)
/usr/bin/openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
  -name "$NAME" -passout "pass:$P12_PASSWORD" -out "$WORK/identity.p12"

# -T lets codesign use the key. If macOS still asks once during install.sh, choose Always Allow.
security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$P12_PASSWORD" -T /usr/bin/codesign >/dev/null

# The certificate is left untrusted on purpose: codesign signs with it anyway, and macOS
# matches Accessibility and Automation grants by its hash, not by trust.
echo "Created \"$NAME\". Next:"
echo "  1. Packaging/install.sh"
echo "  2. System Settings → Privacy & Security → Accessibility: remove the old TabsManager,"
echo "     add /Applications/TabsManager.app, then reopen TabsManager. Later rebuilds keep it."
