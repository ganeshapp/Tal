#!/bin/bash
# Creates one permanent Android release key for all personal apps and stores its
# location and password in ~/.gradle/gradle.properties. Never overwrites a key.
set -euo pipefail
umask 077
keys="$HOME/keys"
keystore="$keys/gapp-release.jks"
props="$HOME/.gradle/gradle.properties"

if [ -e "$keystore" ]; then echo "$keystore already exists; nothing changed."; exit 1; fi
if grep -q '^GAPP_KEY' "$props" 2>/dev/null; then echo "$props already has GAPP_KEY settings; nothing changed."; exit 1; fi

read -rsp "Choose a password (12+ letters and digits): " KEY_PASSWORD; echo
read -rsp "Type it again: " again; echo
if [ "$KEY_PASSWORD" != "$again" ]; then echo "Passwords do not match."; exit 1; fi
if ! [[ "$KEY_PASSWORD" =~ ^[A-Za-z0-9]{12,}$ ]]; then echo "Use at least 12 characters, letters and digits only."; exit 1; fi
export KEY_PASSWORD

mkdir -p "$keys" "$HOME/.gradle"
if [ -f "$HOME/.android/debug.keystore" ] && [ ! -e "$keys/old-debug.keystore" ]; then
  cp "$HOME/.android/debug.keystore" "$keys/old-debug.keystore"
fi
keytool -genkeypair -keystore "$keystore" -storetype PKCS12 -alias gapp \
  -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=gapp" \
  -storepass:env KEY_PASSWORD -keypass:env KEY_PASSWORD
printf '\nGAPP_KEYSTORE_FILE=%s\nGAPP_KEYSTORE_PASSWORD=%s\nGAPP_KEY_ALIAS=gapp\n' "$keystore" "$KEY_PASSWORD" >> "$props"
chmod 600 "$props"
keytool -list -v -keystore "$keystore" -alias gapp -storepass:env KEY_PASSWORD | grep 'SHA256:'
echo "Done. Back up $keys and the password now."
