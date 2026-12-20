#!/usr/bin/env bash
# Models whose licence forbids publishing them as files (Sketchfab Standard: usable in the game,
# not to be made downloadable on their own; the CGTrader Huey is royalty free but not CC either) are kept in the public repo only encrypted, under
# assets/licensed/<name>.enc. The key is derived from the APK signing keystore, which is not in
# the repo: GitHub Actions has it as the ANDROID_DEBUG_KEYSTORE_BASE64 secret, and the project's
# shared files keep a copy (apk/keystore/debug.keystore).
#
#   tools/licensed_models.sh decrypt <debug.keystore>   # assets/licensed/*.enc -> models/*
#   tools/licensed_models.sh encrypt <debug.keystore>   # models/<listed> -> assets/licensed/*.enc
#
# The decrypted models (and the textures Godot extracts from them) are .gitignored.
set -euo pipefail
cd "$(dirname "$0")/.."
MODELS=(mi2.glb huey.glb)
mode=${1:?encrypt or decrypt}
ks=${2:?path to debug.keystore}
# optional 3rd+ args: only these models (e.g. huey.glb), so the others keep their .enc bytes
if [ $# -gt 2 ]; then MODELS=("${@:3}"); fi
key=$(sha256sum "$ks" | cut -d' ' -f1)
for m in "${MODELS[@]}"; do
  case "$mode" in
    encrypt)
      openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -in "models/$m" -out "assets/licensed/$m.enc" -pass "pass:$key"
      echo "encrypted models/$m -> assets/licensed/$m.enc" ;;
    decrypt)
      if [ -f "assets/licensed/$m.enc" ]; then
        openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -in "assets/licensed/$m.enc" -out "models/$m" -pass "pass:$key"
        echo "decrypted assets/licensed/$m.enc -> models/$m"
      fi ;;
    *) echo "encrypt or decrypt" >&2; exit 2 ;;
  esac
done
