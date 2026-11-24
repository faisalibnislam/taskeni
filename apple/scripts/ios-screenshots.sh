#!/bin/bash
# Screenshots of every iPhone/iPad screen on the sample data, light and dark, at the default and the
# largest accessibility text size. Uses the Debug build already in the derived data folder.
#
# Usage (from apple/):
#   scripts/ios-screenshots.sh <out-dir> <udid> <device-label> [derived-data]
# Example:
#   scripts/ios-screenshots.sh ~/Desktop/shots 9BCCCD2B-… iphone build/DD-rebuild
#
# Sections are Router.applyLaunchSection's names. Set SECTIONS="home inbox" to limit, WAIT=<s> to
# change the settle time, MODES="light-default dark-ax" to pick combinations.
set -euo pipefail

OUT=${1:?out dir}
UDID=${2:?simulator udid}
LABEL=${3:?device label}
DD=${4:-build/DD-rebuild}
WAIT=${WAIT:-4}
APP="$DD/Build/Products/Debug-iphonesimulator/Taskeni.app"
SECTIONS=${SECTIONS:-"home mytasks inbox search boards board board-list board-table board-calendar board-timeline boardsettings task quickadd keni team person reports activity analytics settings settings.profile settings.security settings.notifications settings.appearance settings.workspace settings.members settings.plan settings.integrations settings.developers settings.data settings.trash settings.importData"}
MODES=${MODES:-"light-default dark-default light-ax dark-ax"}

mkdir -p "$OUT"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl install "$UDID" "$APP"
# A clean status bar for the owner's set.
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 >/dev/null 2>&1 || true

for mode in $MODES; do
  appearance=${mode%-*}
  size=${mode#*-}
  xcrun simctl ui "$UDID" appearance "$appearance"
  if [ "$size" = "ax" ]; then
    xcrun simctl ui "$UDID" content_size accessibility-extra-extra-extra-large
  else
    xcrun simctl ui "$UDID" content_size large
  fi
  for s in $SECTIONS; do
    xcrun simctl terminate "$UDID" app.taskeni.ios >/dev/null 2>&1 || true
    xcrun simctl launch "$UDID" app.taskeni.ios --demo-data --section "$s" >/dev/null
    sleep "$WAIT"
    xcrun simctl io "$UDID" screenshot "$OUT/$s-$LABEL-$appearance-$size.png" >/dev/null 2>&1
    echo "$OUT/$s-$LABEL-$appearance-$size.png"
  done
done

xcrun simctl ui "$UDID" appearance light
xcrun simctl ui "$UDID" content_size large
xcrun simctl status_bar "$UDID" clear >/dev/null 2>&1 || true
