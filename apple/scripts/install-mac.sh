#!/usr/bin/env bash
# Builds the Mac app (Release, signed with the team in Config/Team.xcconfig) and installs it as
# /Applications/Taskeni.app, replacing the copy there. Quits a running Taskeni first and opens the
# new one afterwards. The build number is the repo's commit count, so About shows which build it is.
#
# Usage: scripts/install-mac.sh [--no-open]
set -euo pipefail
cd "$(dirname "$0")/.."

DEST="/Applications/Taskeni.app"
PRODUCT="build/DerivedData/Build/Products/Release/Taskeni.app"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"

if [ ! -f Config/Team.xcconfig ]; then
  echo "Config/Team.xcconfig is missing: copy Config/Team.xcconfig.example and set your team." >&2
  exit 1
fi

echo "Building Taskeni (build $BUILD_NUMBER)…"
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-macOS -configuration Release \
  -derivedDataPath build/DerivedData -allowProvisioningUpdates -allowProvisioningDeviceRegistration CURRENT_PROJECT_VERSION="$BUILD_NUMBER" build -quiet

codesign --verify --deep --strict "$PRODUCT"

# Quit the running copy (politely, then for sure) so the bundle can be replaced.
if pgrep -xq Taskeni; then
  osascript -e 'tell application id "app.taskeni.mac" to quit' >/dev/null 2>&1 || true
  for _ in $(seq 1 20); do pgrep -xq Taskeni || break; sleep 0.25; done
  pkill -x Taskeni 2>/dev/null || true
fi

rm -rf "$DEST"
ditto "$PRODUCT" "$DEST"
# Make sure Launch Services, Spotlight and "Open with" point at the installed copy.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST"
echo "Installed $DEST ($(defaults read "$DEST/Contents/Info" CFBundleShortVersionString) build $BUILD_NUMBER)"

[ "${1:-}" = "--no-open" ] || open "$DEST"
