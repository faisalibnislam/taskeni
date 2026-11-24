#!/bin/zsh
# Launches the Debug Mac app with sample data and captures its main window.
#   apple/scripts/mac-screenshot.sh <out.png> [--section home] [--appearance dark] [--type-size xxxLarge] [other launch args]
# Uses the build in $TASKENI_DD (see mac-build.sh). Only this Debug build is launched and quit (never
# an installed Taskeni). One capture at a time across checkouts (a lock), since sessions share the screen.
apple="${0:A:h:h}"
dd="${TASKENI_DD:-/private/tmp/taskeni-dd-${apple:h:t}}"
bin="$dd/Build/Products/Debug/Taskeni.app/Contents/MacOS/Taskeni"
out="$1"; shift
args=(--demo-data -ApplePersistenceIgnoreState YES)
while (( $# )); do
  case $1 in
    --appearance) args+=(--appearance "$2"); [[ $2 == dark ]] && args+=(-AppleInterfaceStyle Dark); shift 2;;
    *) args+=("$1"); shift;;
  esac
done
tool="/private/tmp/mac-window-shot-$USER"
[[ -x $tool && $tool -nt "$apple/scripts/mac-window-shot.swift" ]] || swiftc -O "$apple/scripts/mac-window-shot.swift" -o "$tool" || exit 1
exec /usr/bin/lockf -t 600 /private/tmp/taskeni-mac-ui.lock /bin/zsh -c '
  "$1" "${@:4}" >/dev/null 2>&1 &
  pid=$!
  sleep ${TASKENI_SHOT_WAIT:-4}
  "$2" $pid "$3"; code=$?
  kill $pid 2>/dev/null; wait $pid 2>/dev/null
  exit $code
' _ "$bin" "$tool" "$out" "${args[@]}"
