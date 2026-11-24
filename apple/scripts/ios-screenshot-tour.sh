#!/bin/bash
# The owner's screenshot set: every screen, light and dark, default and the largest accessibility
# text size, through ScreenTourUITests (which rotates the iPad to landscape for the sidebar).
#
# Usage (from apple/): scripts/ios-screenshot-tour.sh <out-dir> <udid> [derived-data]
# MODES="light-default dark-ax" limits the combinations; SECTIONS="home inbox" limits the screens.
set -euo pipefail
OUT=${1:?out dir}
UDID=${2:?simulator udid}
DD=${3:-build/DD}
MODES=${MODES:-"light-default dark-default light-ax dark-ax"}

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 >/dev/null 2>&1 || true
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-iOS -destination "id=$UDID" -derivedDataPath "$DD" build-for-testing -quiet
for mode in $MODES; do
  xcrun simctl ui "$UDID" appearance "${mode%-*}"
  if [ "${mode#*-}" = "ax" ]; then xcrun simctl ui "$UDID" content_size accessibility-extra-extra-extra-large
  else xcrun simctl ui "$UDID" content_size large; fi
  TEST_RUNNER_TASKENI_TOUR="$OUT" TEST_RUNNER_TASKENI_TOUR_MODE="$mode" TEST_RUNNER_TASKENI_TOUR_SECTIONS="${SECTIONS:-}" \
    xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-iOS -destination "id=$UDID" -derivedDataPath "$DD" \
    test-without-building -only-testing:Taskeni-iOSUITests/ScreenTourUITests -quiet || echo "tour run $mode had failures"
done
xcrun simctl ui "$UDID" appearance light
xcrun simctl ui "$UDID" content_size large
xcrun simctl status_bar "$UDID" clear >/dev/null 2>&1 || true
ls "$OUT" | wc -l
