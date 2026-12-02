#!/usr/bin/env bash
# Makes Taskeni's designed disk image: a light window in the site's branding with the Taskeni logo, the app
# and Applications side by side on a white card, a stepped hop between them like the mark, "Drag Taskeni to
# Applications" in Geist, and the app's icon as the volume icon. Signing and notarizing stay with the caller.
#
#   scripts/dmg/make-dmg.sh <Taskeni.app> <out.dmg>
#
# Needs Swift (Xcode) and Python 3; dmgbuild is installed once into a private venv in the cache folder
# (shared with the Macloving DMG designer). No Finder scripting, so it runs headless.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
APP=$1; OUT=$2
DMGBUILD_VERSION=1.6.5
VENV=${DMG_DESIGNER_VENV:-$HOME/Library/Caches/macloving-release/dmgbuild-venv}

if ! "$VENV/bin/dmgbuild" --help > /dev/null 2>&1; then
  python3 -m venv "$VENV" && "$VENV/bin/pip" install -q --disable-pip-version-check "dmgbuild==$DMGBUILD_VERSION"
fi

ART=$(mktemp -d)
trap 'rm -rf "$ART"' EXIT
swift "$HERE/render.swift" "$APP" "$ART"
tiffutil -cathidpicheck "$ART/background.png" "$ART/background@2x.png" -out "$ART/background.tiff" 2> /dev/null

mkdir "$ART/volume.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s "$ART/icon-1024.png" --out "$ART/volume.iconset/icon_${s}x${s}.png" > /dev/null
  sips -z $((s * 2)) $((s * 2)) "$ART/icon-1024.png" --out "$ART/volume.iconset/icon_${s}x${s}@2x.png" > /dev/null
done
iconutil -c icns "$ART/volume.iconset" -o "$ART/volume.icns"

rm -f "$OUT"
"$VENV/bin/dmgbuild" -s "$HERE/settings.py" -D app="$APP" -D art="$ART" "Taskeni" "$OUT" > /dev/null
echo "Designed disk image: $OUT"
