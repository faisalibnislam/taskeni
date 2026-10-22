#!/usr/bin/env bash
# Builds a Developer ID–signed Taskeni.app, notarizes it and staples the ticket.
#
# Needs a paid Apple Developer account:
#   1. A "Developer ID Application" certificate in your login keychain.
#   2. Config/Team.xcconfig with your team id (copy Config/Team.xcconfig.example).
#   3. A notarytool keychain profile — created once, interactively, so no secret is ever stored
#      in this repo or in shell history:
#        xcrun notarytool store-credentials "taskeni-notary" --apple-id you@example.com --team-id ABCDE12345
#      (it prompts for an app-specific password and saves everything in the Keychain).
#
# Usage: scripts/notarize.sh [keychain-profile]   (default profile: taskeni-notary)
set -euo pipefail
cd "$(dirname "$0")/.."

PROFILE="${1:-${NOTARY_PROFILE:-taskeni-notary}}"
BUILD="build/release"
ARCHIVE="$BUILD/Taskeni.xcarchive"
EXPORT="$BUILD/export"
ZIP="$BUILD/Taskeni.zip"

if [ ! -f Config/Team.xcconfig ]; then
  echo "Config/Team.xcconfig is missing — copy Config/Team.xcconfig.example and set your team." >&2
  exit 1
fi

rm -rf "$BUILD" && mkdir -p "$BUILD"

TEAM="$(sed -n 's/^TASKENI_TEAM *= *//p' Config/Team.xcconfig | tr -d '[:space:]')"
cat > "$BUILD/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>${TEAM}</string>
  <key>signingStyle</key><string>automatic</string>
</dict></plist>
PLIST

echo "▸ Archiving (Release, hardened runtime)…"
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-macOS -configuration Release \
  -archivePath "$ARCHIVE" -allowProvisioningUpdates archive

echo "▸ Exporting with Developer ID…"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" -exportOptionsPlist "$BUILD/ExportOptions.plist" -allowProvisioningUpdates

APP="$EXPORT/Taskeni.app"
codesign --verify --deep --strict --verbose=2 "$APP"

echo "▸ Submitting to the notary service (profile: $PROFILE)…"
ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait

echo "▸ Stapling…"
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose "$APP"

# A distributable zip of the stapled app.
rm -f "$ZIP" && ditto -c -k --keepParent "$APP" "$ZIP"
echo "✓ Notarized: $APP"
echo "✓ Zip for distribution: $ZIP"
