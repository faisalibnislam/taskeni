#!/usr/bin/env bash
# Regenerates the macOS and iOS app icons (asset catalogs, plus a reference Taskeni.icns) from the
# Taskeni mark.
#
# Master: a 1024 render of public/icons/icon.svg on the macOS icon grid (scripts/render-icon.swift).
# Fallback when Swift isn't available: public/icons/icon-512.png padded onto the grid with sips.
# Sizes are produced with sips; the .icns with iconutil.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(cd .. && pwd)"
SET="macOS/Taskeni/Resources/Assets.xcassets/AppIcon.appiconset"
IOS_SET="iOS/Taskeni/Resources/Assets.xcassets/AppIcon.appiconset"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if ! swift scripts/render-icon.swift "$WORK/master.png" >/dev/null 2>&1; then
  echo "render-icon.swift failed; padding public/icons/icon-512.png instead" >&2
  sips -z 412 412 "$ROOT/public/icons/icon-512.png" --out "$WORK/art.png" >/dev/null
  sips --padToHeightWidth 512 512 "$WORK/art.png" --out "$WORK/padded.png" >/dev/null
  sips -z 1024 1024 "$WORK/padded.png" --out "$WORK/master.png" >/dev/null
fi

mkdir -p "$SET" "$WORK/Taskeni.iconset"
for spec in 16:16x16 32:16x16@2x 32:32x32 64:32x32@2x 128:128x128 256:128x128@2x 256:256x256 512:256x256@2x 512:512x512 1024:512x512@2x; do
  px="${spec%%:*}"; name="${spec#*:}"
  sips -z "$px" "$px" "$WORK/master.png" --out "$SET/icon_${name}.png" >/dev/null
  cp "$SET/icon_${name}.png" "$WORK/Taskeni.iconset/icon_${name}.png"
done

cat > "$SET/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "icon_16x16.png", "idiom" : "mac", "scale" : "1x", "size" : "16x16" },
    { "filename" : "icon_16x16@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "16x16" },
    { "filename" : "icon_32x32.png", "idiom" : "mac", "scale" : "1x", "size" : "32x32" },
    { "filename" : "icon_32x32@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "32x32" },
    { "filename" : "icon_128x128.png", "idiom" : "mac", "scale" : "1x", "size" : "128x128" },
    { "filename" : "icon_128x128@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "128x128" },
    { "filename" : "icon_256x256.png", "idiom" : "mac", "scale" : "1x", "size" : "256x256" },
    { "filename" : "icon_256x256@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "256x256" },
    { "filename" : "icon_512x512.png", "idiom" : "mac", "scale" : "1x", "size" : "512x512" },
    { "filename" : "icon_512x512@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "512x512" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON

# iOS: one 1024 opaque, full-bleed image; Xcode derives the other sizes.
mkdir -p "$IOS_SET"
if ! swift scripts/render-icon.swift "$WORK/ios.png" --ios >/dev/null 2>&1; then
  sips -s format png "$ROOT/public/icons/icon-512.png" --out "$WORK/ios512.png" >/dev/null
  sips -z 1024 1024 "$WORK/ios512.png" --out "$WORK/ios.png" >/dev/null
fi
# Flatten onto yellow so there's no alpha channel (App Store requirement).
sips -s format jpeg "$WORK/ios.png" --out "$WORK/ios.jpg" >/dev/null && sips -s format png "$WORK/ios.jpg" --out "$IOS_SET/icon-1024.png" >/dev/null
cat > "$IOS_SET/Contents.json" <<'JSON'
{
  "images" : [ { "filename" : "icon-1024.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" } ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON

mkdir -p build && iconutil -c icns "$WORK/Taskeni.iconset" -o "build/Taskeni.icns"
echo "Updated $SET, $IOS_SET and build/Taskeni.icns (reference only; builds use the asset catalogs)"
