#!/usr/bin/env bash
# Builds the iPhone and iPad app for TestFlight: a Release archive signed by team 7K32QQ2FX8,
# exported for App Store Connect (production push, App Group, widgets and share extension). The app is
# Taskeni-iOSShell: native navigation and lists around the web app bundled inside it
# (docs/IOS_HYBRID_PLAN.md), so the web app is built first (npm run build:ios-web).
#
#   scripts/testflight-ios.sh            archive + export build/testflight/TaskeniShell.ipa, and
#                                        validate it with App Store Connect (nothing is uploaded)
#   scripts/testflight-ios.sh --upload   …then upload it; it appears in TestFlight after processing
#
# Needs: Config/Team.xcconfig, Xcode signed in to the team (automatic signing creates the App IDs
# and profiles), the app record for app.taskeni.ios in App Store Connect, and the App Store Connect
# API key HS88CK5RQF in ~/.appstoreconnect/private_keys/ (validate/upload), and for readable Sentry
# crash reports a Sentry token (see scripts/sentry-dsyms.sh). The version is
# ../VERSION (or --version 1.1.00); the hidden build number is the commit count.
set -euo pipefail
cd "$(dirname "$0")/.."

UPLOAD=0; VERSION=""; SCHEME="Taskeni-iOSShell"; PRODUCT="TaskeniShell"
while [ $# -gt 0 ]; do
  case "$1" in
    --upload) UPLOAD=1 ;;
    --shell) ;; # the only iOS app now (kept so older notes still work)
    --version) VERSION="$2"; shift ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done

KEY_ID="HS88CK5RQF"
ISSUER="9479ebb4-e44a-45b4-bfef-e625408057ae"
KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_$KEY_ID.p8"
# One version for every platform, in ../VERSION (MAJOR.UPDATE.PATCH; see scripts/release.mjs). The build
# number is internal (Apple and Sparkle need one that only goes up) and is never shown.
[ -n "$VERSION" ] || VERSION="$(tr -d '[:space:]' < ../VERSION)"
echo "$VERSION" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0[0-9]|[1-9][0-9]+)$' || { echo "Version \"$VERSION\" isn't MAJOR.UPDATE.PATCH (for example 1.0.00 or 1.10.100)." >&2; exit 1; }
BUILD_NUMBER="$(git rev-list --count HEAD)"
OUT="build/testflight"
ARCHIVE="$OUT/$SCHEME.xcarchive"
IPA="$OUT/$PRODUCT.ipa"

[ -f Config/Team.xcconfig ] || { echo "Config/Team.xcconfig is missing." >&2; exit 1; }
[ -f "$KEY_PATH" ] || { echo "Missing $KEY_PATH." >&2; exit 1; }
TEAM="$(sed -n 's/^TASKENI_TEAM *= *//p' Config/Team.xcconfig | tr -d '[:space:]')"

echo "▸ Taskeni for iPhone and iPad $VERSION ($SCHEME, build $BUILD_NUMBER)"
rm -rf "$OUT" && mkdir -p "$OUT"

echo "▸ Building the bundled web app…"
(cd .. && npm run build:ios-web >/dev/null)
[ -f iOS/WebApp/index.html ] || { echo "The bundled web app (iOS/WebApp) didn't build." >&2; exit 1; }
# The shell signs with manually managed App Store profiles: its Associated Domains capability
# (app links) isn't in the Xcode-managed ones, and this Mac can't regenerate those (no Xcode
# account; the API key's Developer role can't cloud-sign). They live in the developer portal as
# "Taskeni iOS App Store", "Taskeni iOS Share App Store" and "Taskeni iOS Widgets App Store" and
# must be installed in ~/Library/Developer/Xcode/UserData/Provisioning Profiles.
SIGNING='  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Apple Distribution</string>
  <key>provisioningProfiles</key><dict>
    <key>app.taskeni.ios</key><string>Taskeni iOS App Store</string>
    <key>app.taskeni.ios.share</key><string>Taskeni iOS Share App Store</string>
    <key>app.taskeni.ios.widgets</key><string>Taskeni iOS Widgets App Store</string>
  </dict>'
cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>teamID</key><string>${TEAM}</string>
${SIGNING}
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST

echo "▸ Archiving (Release)…"
xcodebuild -project Taskeni.xcodeproj -scheme "$SCHEME" -configuration Release -derivedDataPath build/DerivedData \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" -allowProvisioningUpdates \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" archive -quiet
scripts/sentry-dsyms.sh "$ARCHIVE" taskeni-ios

echo "▸ Exporting for App Store Connect…"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT" -exportOptionsPlist "$OUT/ExportOptions.plist" -allowProvisioningUpdates -quiet

# Push from TestFlight and App Store builds needs the production APNs entitlement.
APP_DIR="$(mktemp -d)"
ditto -x -k "$IPA" "$APP_DIR"
codesign -d --entitlements :- "$APP_DIR/Payload/$PRODUCT.app" 2>/dev/null | grep -A1 "aps-environment" | grep -q production \
  || { echo "The exported app isn't signed for production push (aps-environment)." >&2; exit 1; }
rm -rf "$APP_DIR"

echo "▸ Validating with App Store Connect…"
xcrun altool --validate-app -f "$IPA" -t ios --apiKey "$KEY_ID" --apiIssuer "$ISSUER"

if [ "$UPLOAD" = 1 ]; then
  echo "▸ Uploading…"
  xcrun altool --upload-app -f "$IPA" -t ios --apiKey "$KEY_ID" --apiIssuer "$ISSUER"
  echo "✓ Uploaded $VERSION. It shows in App Store Connect › TestFlight after Apple processes it (usually 5–30 minutes)."
else
  echo "✓ $IPA ($VERSION) — validated, not uploaded."
fi
