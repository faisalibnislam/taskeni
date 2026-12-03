#!/bin/zsh
# Builds or tests the Mac app from this checkout, printing only errors and results.
#   apple/scripts/mac-build.sh build                 # Mac app
#   apple/scripts/mac-build.sh test -only-testing:Taskeni-macOSUITests/HomeUITests
#   apple/scripts/mac-build.sh ios                   # the iPhone/iPad app still compiles
# Derived data: $TASKENI_DD, default /private/tmp/taskeni-dd-<checkout folder name> (internal disk).
set -o pipefail
apple="${0:A:h:h}"
cd "$apple" || exit 1
dd="${TASKENI_DD:-/private/tmp/taskeni-dd-${apple:h:t}}"
[[ -f Config/Team.xcconfig ]] || echo "warning: no apple/Config/Team.xcconfig (ad-hoc signing)"
xcodegen -q || exit 1
if [[ $1 == ios ]]; then
  set -- -scheme Taskeni-iOSShell -destination 'generic/platform=iOS Simulator' build
else
  set -- -scheme Taskeni-macOS "$@"
fi
log="$dd.log"
mkdir -p "${dd:h}"
if [[ " $* " == *" test "* ]]; then
  # UI tests drive the shared screen and the app by its bundle id: one run at a time across checkouts.
  /usr/bin/lockf -t 3600 /private/tmp/taskeni-mac-ui.lock xcodebuild -project Taskeni.xcodeproj -configuration Debug -derivedDataPath "$dd" "$@" > "$log" 2>&1
else
  xcodebuild -project Taskeni.xcodeproj -configuration Debug -derivedDataPath "$dd" "$@" > "$log" 2>&1
fi
code=$?
/usr/bin/awk '/error:|\*\* .* (SUCCEEDED|FAILED) \*\*|Executed [0-9]+ test|failed \(/' "$log" | /usr/bin/sed 's|.*/apple/||' | /usr/bin/sort -u | /usr/bin/head -80
echo "(full log: $log)"
exit $code
