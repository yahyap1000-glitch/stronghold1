#!/usr/bin/env bash
# Creates a throw-away DEBUG keystore (same credentials Android Studio uses). Never use it for releases.
set -euo pipefail
OUT="${1:-$HOME/.android/debug.keystore}"
mkdir -p "$(dirname "$OUT")"
[ -f "$OUT" ] && { echo "exists: $OUT"; exit 0; }
keytool -genkeypair -v -keystore "$OUT" -storepass android -keypass android \
  -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
  -dname "CN=Android Debug,O=Android,C=US" -storetype PKCS12
echo "created: $OUT"
