#!/bin/bash
# Launches the Debug app in demo mode on an emulator and saves a screenshot.
#   scripts/demo-shot.sh <serial> <section|-> <out.png> [extra am args...]
# Example: scripts/demo-shot.sh emulator-5554 inbox /tmp/inbox.png
# Prints any crash from logcat.
set -u
SERIAL="$1"; SECTION="$2"; OUT="$3"; shift 3
ADB="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"
export ANDROID_SERIAL="$SERIAL"
"$ADB" shell am force-stop app.taskeni.android
"$ADB" logcat -c
ARGS=(--ez demo true)
[ "$SECTION" != "-" ] && ARGS+=(--es section "$SECTION")
"$ADB" shell am start -n app.taskeni.android/.MainActivity "${ARGS[@]}" "$@" > /dev/null
sleep "${WAIT:-5}"
"$ADB" exec-out screencap -p > "$OUT"
"$ADB" logcat -d -b crash | awk 'NR<=40'
echo "saved $OUT"
