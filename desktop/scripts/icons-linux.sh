#!/usr/bin/env bash
# Regenerates the Linux app icons in desktop/packaging/linux/icons/hicolor from the Taskeni mark
# (public/icons/icon.svg). Linux icons keep a margin around the tile (GNOME and Flathub icon
# guidelines), so the 512 tile is drawn at 448 with 32 px on each side.
#
#   desktop/scripts/icons-linux.sh        needs rsvg-convert (librsvg2-bin); run it in the Linux VM
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT="$(pwd)"
OUT="desktop/packaging/linux/icons/hicolor"
ID="app.taskeni.Taskeni"
command -v rsvg-convert >/dev/null || { echo "rsvg-convert is missing (apt install librsvg2-bin)." >&2; exit 1; }

# The mark without its own <svg> wrapper, nested in a padded canvas.
INNER="$(sed -e 's/^<svg[^>]*>//' -e 's#</svg>\s*$##' "$ROOT/public/icons/icon.svg")"
mkdir -p "$OUT/scalable/apps"
cat > "$OUT/scalable/apps/$ID.svg" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512"><g transform="translate(32 32) scale(0.875)">$INNER</g></svg>
SVG

for px in 16 24 32 48 64 128 256 512; do
  mkdir -p "$OUT/${px}x${px}/apps"
  rsvg-convert -w "$px" -h "$px" "$OUT/scalable/apps/$ID.svg" -o "$OUT/${px}x${px}/apps/$ID.png"
done
# The Tauri bundler and the AppImage take their icons from desktop/src-tauri/icons; these are the
# same pictures under the app id, for the Flatpak, the Snap and AppStream.
echo "✓ $OUT"
