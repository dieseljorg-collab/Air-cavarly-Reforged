#!/usr/bin/env bash
# Builds the signed APK headlessly: Godot's release form, whose scripts run up to twice as fast
# as the debug form's, signed with the same key as every build so far so it installs over them.
# Used by .github/workflows/build-apk.yml,
# and works the same in a cloud container.
#
# Needs these environment variables:
#   GODOT          path to the Godot 4.5.1 editor binary
#   ANDROID_SDK    Android SDK folder (needs build-tools/<ver>/apksigner and zipalign)
#   JAVA_SDK       JDK folder (17 or 21)
#   KEYSTORE       path to the debug keystore (alias androiddebugkey, password android)
#   VERSION_CODE   Android versionCode (must keep going up so phones accept the update)
#   VERSION_NAME   version shown to the player, e.g. 0.12.3
#   OUT            output APK path
# Export templates must already be in ~/.local/share/godot/export_templates/4.5.1.stable/.
set -euo pipefail
: "${GODOT:?}" "${ANDROID_SDK:?}" "${JAVA_SDK:?}" "${KEYSTORE:?}" "${VERSION_CODE:?}" "${VERSION_NAME:?}" "${OUT:?}"

cd "$(dirname "$0")/../.."

mkdir -p "$HOME/.config/godot"
cat > "$HOME/.config/godot/editor_settings-4.5.tres" <<TRES
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_SDK"
export/android/java_sdk_path = "$JAVA_SDK"
export/android/debug_keystore = "$KEYSTORE"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
TRES
# Godot also reads these, which wins over the editor settings file.
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KEYSTORE"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER="androiddebugkey"
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="android"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEYSTORE"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="androiddebugkey"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="android"

sed -i -E "s/^version\/code=.*/version\/code=${VERSION_CODE}/; s/^version\/name=.*/version\/name=\"${VERSION_NAME}\"/" export_presets.cfg
grep -E '^version/' export_presets.cfg
# the game shows it on its crash page
sed -i -E "s/^config\/version=.*/config\/version=\"${VERSION_NAME}\"/" project.godot
grep '^config/version' project.godot

# Textures of newly added models: compressed for phone GPUs.
python3 tools/perf/phone_textures.py

# The import pass can crash on exit after finishing; the export below still works.
"$GODOT" --headless --import || echo "import exited with $? (known harmless crash at exit)"

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
"$GODOT" --headless --export-release "Android" "$OUT"
test -s "$OUT" || { echo "Export produced no APK"; exit 1; }
ls -l "$OUT"
