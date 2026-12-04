#!/usr/bin/env bash
# Build NBA2K20 (com.t2ksports.nba2k20and) with the MyCareer save embedded.
#
# Usage: ./build.sh [base.apk] [output.apk]
#
# Steps:
#   1. disassemble classes2.dex
#   2. add SaveInstaller + hook MTDataFilesProvider.onCreate
#   3. reassemble classes2.dex
#   4. byte-patch libnba2k20_clean_opt.so (player/cloth LOD + v4 height/roster hooks)
#   5. replace both entries inside the APK, drop the old signature, add save + roster assets
#   6. zipalign + sign with the AOSP testkey (same cert as the installed APK)
set -euo pipefail

BASE_APK="${1:-base.apk}"
OUT_APK="${2:-NBA2K20-TIMBERWOLVES-170-v4.apk}"
WORK="work"
SMALI_TOOLS="https://bitbucket.org/JesusFreke/smali/downloads"

# Native quality settings (override from the workflow inputs if desired).
PLAYER_LOD="${PLAYER_LOD:-1}"          # 0 = leave alone, 1..4 = force this LOD
CLOTH_MODE="${CLOTH_MODE:-static}"     # static = no cloth sim, default = leave alone
SKIP_HEIGHT_POPUP="${SKIP_HEIGHT_POPUP:-1}"
export PLAYER_LOD CLOTH_MODE SKIP_HEIGHT_POPUP

if [ ! -f "$BASE_APK" ]; then
  echo "base apk not found: $BASE_APK" >&2
  exit 1
fi

command -v zip >/dev/null || { sudo apt-get update -qq && sudo apt-get install -y -qq zip; }

rm -rf "$WORK"
mkdir -p "$WORK/dex" "$WORK/ziproot/assets"

echo "== downloading smali tools"
curl -fsSL --retry 3 --retry-delay 3 -o "$WORK/baksmali.jar" "$SMALI_TOOLS/baksmali-2.5.2.jar"
curl -fsSL --retry 3 --retry-delay 3 -o "$WORK/smali.jar" "$SMALI_TOOLS/smali-2.5.2.jar"

echo "== extracting classes2.dex"
unzip -o -q "$BASE_APK" classes2.dex -d "$WORK/dex"

echo "== disassembling"
java -jar "$WORK/baksmali.jar" d "$WORK/dex/classes2.dex" -o "$WORK/smali" -a 28

echo "== patching smali"
python3 patch_smali.py "$WORK/smali"

echo "== assembling classes2.dex"
java -jar "$WORK/smali.jar" a -a 28 -j "$(nproc)" -o "$WORK/dex/classes2.dex" "$WORK/smali"
ls -l "$WORK/dex/classes2.dex"

echo "== repacking APK (dex, native lib, assets)"
cp "$BASE_APK" "$WORK/unsigned.apk"
(cd "$WORK/dex" && zip -q -X ../unsigned.apk classes2.dex)

echo "== patching native lib (player_lod=$PLAYER_LOD cloth_mode=$CLOTH_MODE skip_popup=$SKIP_HEIGHT_POPUP)"
mkdir -p "$WORK/lib/arm64-v8a"
python3 patch_native.py "$BASE_APK" "$WORK/lib/arm64-v8a/libnba2k20_clean_opt.so"
(cd "$WORK" && zip -q -X unsigned.apk lib/arm64-v8a/libnba2k20_clean_opt.so)
unzip -p "$WORK/unsigned.apk" lib/arm64-v8a/libnba2k20_clean_opt.so | cmp - "$WORK/lib/arm64-v8a/libnba2k20_clean_opt.so"
unzip -v "$WORK/unsigned.apk" lib/arm64-v8a/libnba2k20_clean_opt.so | tail -1

# old signature must go, otherwise apksigner produces a broken v1 signature
zip -q -d "$WORK/unsigned.apk" 'META-INF/MANIFEST.MF' 'META-INF/*.SF' 'META-INF/*.RSA' 'META-INF/*.DSA' 'META-INF/*.EC' || true

cp assets/mc_tw170.cmg "$WORK/ziproot/assets/mc_tw170.cmg"
cp assets/city.ros "$WORK/ziproot/assets/city.ros"
(cd "$WORK/ziproot" && zip -q -X -0 ../unsigned.apk assets/mc_tw170.cmg assets/city.ros)

echo "== zipalign"
zipalign -f -p 4 "$WORK/unsigned.apk" "$WORK/aligned.apk"

echo "== signing"
apksigner sign \
  --key keys/testkey.pk8 \
  --cert keys/testkey.x509.pem \
  --min-sdk-version 18 \
  --v1-signing-enabled true \
  --v2-signing-enabled true \
  --v3-signing-enabled true \
  --out "$OUT_APK" "$WORK/aligned.apk"

echo "== verify"
apksigner verify --print-certs "$OUT_APK"
zipalign -c -p 4 "$OUT_APK"
unzip -l "$OUT_APK" | grep -E 'classes2\.dex|assets/mc_tw170\.cmg|assets/city\.ros|META-INF/' || true

ls -l "$OUT_APK"
sha256sum "$OUT_APK"
