#!/usr/bin/env bash
# Provision a testing-only signing key from a developer-owned machine.
set -euo pipefail
repo="${1:?Usage: bash tools/setup_android_debug_signing.sh owner/repository}"
keystore="${HOME}/.android/rpg-game-debug.keystore"
umask 077

# Do not rotate an existing secret, even if another developer has a local key.
existing=$(gh secret list --repo "$repo" --json name --jq '.[].name')
if grep -Fxq ANDROID_DEBUG_KEYSTORE_BASE64 <<< "$existing"; then
  echo "Signing secret already exists. Refusing to replace it."
  exit 0
fi

mkdir -p "$(dirname "$keystore")"
if [ ! -e "$keystore" ]; then
  keytool -genkeypair -keystore "$keystore" -storetype PKCS12 \
    -storepass android -keypass android -alias androiddebugkey -keyalg RSA \
    -keysize 2048 -validity 10000 -dname "CN=RPG Game Debug,O=Development,C=US"
fi
keytool -list -keystore "$keystore" -storepass android -alias androiddebugkey >/dev/null
# Pipe the key directly into GitHub CLI; do not print or commit it.
base64 < "$keystore" | tr -d '\n' | gh secret set ANDROID_DEBUG_KEYSTORE_BASE64 --repo "$repo"
echo "Debug signing configured. Keep a private backup of $keystore."
