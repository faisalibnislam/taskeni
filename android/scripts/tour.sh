#!/bin/bash
# Screenshot tour of the Debug app in demo mode on the three Android 17 emulators (or any you pass).
#   scripts/tour.sh <out-dir> [serial:label ...]
# Default devices: the first emulators running Taskeni_Phone_API37, Taskeni_Tablet_API37 and
# Taskeni_Desktop_API37. Captures every core screen in light and dark, plus sign-in.
set -u
OUT="$1"; shift
ADB="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"
HERE="$(cd "$(dirname "$0")" && pwd)"
APK="$HERE/../app/build/outputs/apk/debug/app-debug.apk"
mkdir -p "$OUT"

DEVICES=("$@")
if [ ${#DEVICES[@]} -eq 0 ]; then
  for s in $("$ADB" devices | awk 'NR>1 && /device$/{print $1}'); do
    case "$("$ADB" -s "$s" emu avd name 2>/dev/null | head -1 | tr -d '\r')" in
      Taskeni_Phone_API37) DEVICES+=("$s:phone") ;;
      Taskeni_Tablet_API37) DEVICES+=("$s:tablet") ;;
      Taskeni_Desktop_API37) DEVICES+=("$s:desktop") ;;
    esac
  done
fi

SECTIONS="home mytasks inbox search boards board board-list board-calendar task quickadd settings settings.appearance"

for pair in "${DEVICES[@]}"; do
  S="${pair%%:*}"; L="${pair##*:}"
  "$ADB" -s "$S" install -r "$APK" > /dev/null
  for mode in light dark; do
    "$ADB" -s "$S" shell cmd uimode night $([ $mode = dark ] && echo yes || echo no) > /dev/null
    for sec in $SECTIONS; do
      WAIT=${WAIT:-5} "$HERE/demo-shot.sh" "$S" "$sec" "$OUT/$L-$mode-$sec.png" > /dev/null
    done
  done
  # Sign-in: a fresh, signed-out app (clears the Debug app's data on the emulator only).
  "$ADB" -s "$S" shell cmd uimode night no > /dev/null
  "$ADB" -s "$S" shell pm clear app.taskeni.android > /dev/null
  "$ADB" -s "$S" shell am start -n app.taskeni.android/.MainActivity > /dev/null
  sleep 4
  "$ADB" -s "$S" exec-out screencap -p > "$OUT/$L-light-signin.png"
  "$ADB" -s "$S" logcat -d -b crash | awk 'NR<=20'
  echo "$L done"
done
