#!/usr/bin/env bash
# Builds the Mac app people download from taskeni.app/download: Developer ID–signed, notarized and
# stapled, in a signed, notarized and stapled disk image, plus the Sparkle appcast that updates
# every installed copy.
#
#   scripts/release-mac.sh                 build, sign and notarize into build/release/ (nothing is published)
#   scripts/release-mac.sh --publish       …then upload to Vercel Blob (store taskeni-downloads):
#                                          mac/b<build>/Taskeni-<version>.dmg, mac/appcast.xml, mac/latest.json
#   scripts/release-mac.sh --skip-notarize build and sign only (a dry run; the image won't open on other Macs)
#
# Options: --version 1.2.00 (default: ../VERSION), --notes notes.md (release
# notes shown in the update window; Markdown paragraphs and "- " lists).
#
# Needs: Config/Team.xcconfig (team 7K32QQ2FX8), the Developer ID Application certificate, the
# notarytool keychain profile (NOTARY_PROFILE, default airly-notary), the Sparkle EdDSA key
# "taskeni" in the login Keychain (generate_keys --account taskeni), and for --publish the Vercel
# CLI linked to the taskeni project; for readable Sentry crash reports, a Sentry token (see
# scripts/sentry-dsyms.sh). The build number is the commit count, as in install-mac.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

PUBLISH=0; NOTARIZE=1; VERSION=""; NOTES=""
while [ $# -gt 0 ]; do
  case "$1" in
    --publish) PUBLISH=1 ;;
    --skip-notarize) NOTARIZE=0 ;;
    --version) VERSION="$2"; shift ;;
    --notes) NOTES="$2"; shift ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done
if [ "$PUBLISH" = 1 ] && [ "$NOTARIZE" = 0 ]; then echo "--publish needs a notarized build." >&2; exit 1; fi

PROFILE="${NOTARY_PROFILE:-airly-notary}"
# One version for every platform, in ../VERSION (MAJOR.UPDATE.PATCH; see scripts/release.mjs). The build
# number is internal (Apple and Sparkle need one that only goes up) and is never shown.
[ -n "$VERSION" ] || VERSION="$(tr -d '[:space:]' < ../VERSION)"
echo "$VERSION" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0[0-9]|[1-9][0-9]+)$' || { echo "Version \"$VERSION\" isn't MAJOR.UPDATE.PATCH (for example 1.0.00 or 1.10.100)." >&2; exit 1; }
BUILD_NUMBER="$(git rev-list --count HEAD)"
NAME="Taskeni-$VERSION"
OUT="build/release"
ARCHIVE="$OUT/Taskeni.xcarchive"
EXPORT="$OUT/export"
APP="$EXPORT/Taskeni.app"
DMG="$OUT/$NAME.dmg"
SPARKLE_BIN="build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin"
FEED_BASE="https://taskeni.app/mac"
BLOB_STORE_URL="https://99hjnor5vkdn6n82.public.blob.vercel-storage.com"

[ -f Config/Team.xcconfig ] || { echo "Config/Team.xcconfig is missing." >&2; exit 1; }
TEAM="$(sed -n 's/^TASKENI_TEAM *= *//p' Config/Team.xcconfig | tr -d '[:space:]')"
# The full name, so another team's Developer ID certificate in the Keychain is never picked.
IDENTITY="$(security find-identity -v -p codesigning | sed -n "s/.*\"\(Developer ID Application: .*($TEAM)\)\"/\1/p" | head -1)"
[ -n "$IDENTITY" ] || { echo "No Developer ID Application certificate for $TEAM." >&2; exit 1; }

echo "▸ Taskeni $VERSION"
rm -rf "$OUT" && mkdir -p "$OUT"
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-macOS -derivedDataPath build/DerivedData -resolvePackageDependencies >/dev/null

cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>${TEAM}</string>
  <key>signingStyle</key><string>automatic</string>
</dict></plist>
PLIST

echo "▸ Archiving (Release, hardened runtime)…"
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-macOS -configuration Release -derivedDataPath build/DerivedData \
  -archivePath "$ARCHIVE" -allowProvisioningUpdates \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" archive -quiet
scripts/sentry-dsyms.sh "$ARCHIVE" taskeni-mac

echo "▸ Exporting with Developer ID…"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" -exportOptionsPlist "$OUT/ExportOptions.plist" -allowProvisioningUpdates -quiet
codesign --verify --deep --strict "$APP"
# Without the public key Sparkle refuses every update.
[ -n "$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$APP/Contents/Info.plist" 2>/dev/null)" ] \
  || { echo "The app has no SUPublicEDKey (run xcodegen after editing project.yml)." >&2; exit 1; }
# Push from the downloaded app needs the production APNs entitlement.
codesign -d --entitlements :- "$APP" 2>/dev/null | grep -A1 "aps-environment" | grep -q production \
  || { echo "The exported app isn't signed for production push (aps-environment)." >&2; exit 1; }

if [ "$NOTARIZE" = 1 ]; then
  echo "▸ Notarizing the app (profile: $PROFILE)…"
  ditto -c -k --keepParent "$APP" "$OUT/Taskeni-app.zip"
  xcrun notarytool submit "$OUT/Taskeni-app.zip" --keychain-profile "$PROFILE" --wait
  xcrun stapler staple "$APP"
  rm -f "$OUT/Taskeni-app.zip"
fi

echo "▸ Making the disk image…"
STAGE="$OUT/dmg"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/Taskeni.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Taskeni" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$DMG" -quiet
rm -rf "$STAGE"
codesign --sign "$IDENTITY" --timestamp "$DMG"

if [ "$NOTARIZE" = 1 ]; then
  echo "▸ Notarizing the disk image…"
  xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
  xcrun stapler staple "$DMG"
  spctl --assess --type open --context context:primary-signature --verbose "$DMG"
fi

echo "▸ Signing the update for Sparkle…"
SIG="$("$SPARKLE_BIN/sign_update" --account taskeni "$DMG")"   # sparkle:edSignature="…" length="…"
SIZE="$(stat -f%z "$DMG")"
SHA256="$(shasum -a 256 "$DMG" | cut -d' ' -f1)"
# A folder per build, so the file people download is simply Taskeni-<version>.dmg.
DMG_URL="$BLOB_STORE_URL/mac/b$BUILD_NUMBER/$NAME.dmg"
DATE_RFC="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"
DATE_ISO="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

# Release notes → simple HTML for the update window (paragraphs and "- " lists).
NOTES_HTML=""
if [ -n "$NOTES" ]; then
  NOTES_HTML="$(python3 - "$NOTES" <<'PY'
import html, sys
out, items, para = [], [], []
def flush():
    if para: out.append("<p>" + html.escape(" ".join(para)) + "</p>"); para.clear()
    if items: out.append("<ul>" + "".join("<li>" + html.escape(i) + "</li>" for i in items) + "</ul>"); items.clear()
for line in open(sys.argv[1], encoding="utf-8"):
    line = line.strip()
    if line.startswith("- "):
        if para: flush()
        items.append(line[2:])
    elif not line: flush()
    else:
        if items: flush()
        para.append(line)
flush()
print("".join(out))
PY
)"
fi

# The oldest macOS the app runs on, from the built app itself.
MIN_MACOS="$(/usr/libexec/PlistBuddy -c "Print LSMinimumSystemVersion" "$APP/Contents/Info.plist")"

cat > "$OUT/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" xmlns:dc="http://purl.org/dc/elements/1.1/">
  <channel>
    <title>Taskeni for Mac</title>
    <link>$FEED_BASE/appcast.xml</link>
    <language>en</language>
    <item>
      <title>Taskeni $VERSION</title>
      <pubDate>$DATE_RFC</pubDate>
      <sparkle:version>$BUILD_NUMBER</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MIN_MACOS</sparkle:minimumSystemVersion>
      <description><![CDATA[$NOTES_HTML]]></description>
      <enclosure url="$DMG_URL" type="application/octet-stream" $SIG />
    </item>
  </channel>
</rss>
XML

cat > "$OUT/latest.json" <<JSON
{"version":"$VERSION","build":$BUILD_NUMBER,"url":"$DMG_URL","size":$SIZE,"sha256":"$SHA256","minimumSystemVersion":"$MIN_MACOS","publishedAt":"$DATE_ISO"}
JSON

echo "✓ $DMG ($((SIZE / 1024 / 1024)) MB)"
echo "✓ $OUT/appcast.xml, $OUT/latest.json"

if [ "$PUBLISH" = 1 ]; then
  echo "▸ Publishing to Vercel Blob…"
  # The image first (a new name per build, cached for good); then the feed and the pointer the
  # download page reads, which are overwritten and cached briefly.
  # The store's read-write token from the repository's .env.local (vercel env pull); never printed.
  # Run from outside the repo so the CLI doesn't also pick up .env.local's OIDC token.
  ROOT="$(cd .. && pwd)"; HERE="$(pwd)"
  TOKEN="$(sed -n 's/^BLOB_READ_WRITE_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "$ROOT/.env.local" 2>/dev/null)"
  [ -n "$TOKEN" ] || { echo "No BLOB_READ_WRITE_TOKEN in $ROOT/.env.local (run: vercel env pull)." >&2; exit 1; }
  put() { (cd /tmp && vercel blob put "$@" --rw-token "$TOKEN" --access public --non-interactive); }
  put "$HERE/$DMG" --pathname "mac/b$BUILD_NUMBER/$NAME.dmg" --content-type application/x-apple-diskimage
  put "$HERE/$OUT/appcast.xml" --pathname mac/appcast.xml --allow-overwrite true --cache-control-max-age 60 --content-type "application/xml; charset=utf-8"
  put "$HERE/$OUT/latest.json" --pathname mac/latest.json --allow-overwrite true --cache-control-max-age 60 --content-type application/json
  echo "✓ Live: https://taskeni.app/download (direct: https://taskeni.app/download/mac)"
fi
