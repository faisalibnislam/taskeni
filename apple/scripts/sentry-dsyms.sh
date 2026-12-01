#!/usr/bin/env bash
# Uploads an archive's debug symbols (dSYMs) to Sentry so crash reports from that build show
# function names, files and lines. Called by release-mac.sh and testflight-ios.sh after archiving.
#
#   scripts/sentry-dsyms.sh <path/to/App.xcarchive> <sentry-project>   (taskeni-mac or taskeni-ios)
#
# Needs sentry-cli (brew install getsentry/tools/sentry-cli) and a Sentry auth token, either
# SENTRY_AUTH_TOKEN in the environment or the token sentry-cli saves with `sentry-cli login`
# (in ~/.sentryclirc). Without either it prints a warning and exits 0: a release never fails
# for lack of symbols, but its crashes show addresses instead of code until symbols are uploaded.
# Set SENTRY_DSYMS_REQUIRED=1 to make a missing token or a failed upload stop the release instead.
set -euo pipefail

ARCHIVE="${1:?usage: sentry-dsyms.sh <archive> <sentry-project>}"
PROJECT="${2:?usage: sentry-dsyms.sh <archive> <sentry-project>}"
ORG="${SENTRY_ORG:-faisal-islam}"
REQUIRED="${SENTRY_DSYMS_REQUIRED:-0}"

skip() {
  echo "⚠︎ Sentry symbols not uploaded: $1" >&2
  [ "$REQUIRED" = 1 ] && exit 1
  exit 0
}

command -v sentry-cli >/dev/null || skip "sentry-cli isn't installed (brew install getsentry/tools/sentry-cli)."
[ -d "$ARCHIVE/dSYMs" ] || skip "$ARCHIVE has no dSYMs folder."
if [ -z "${SENTRY_AUTH_TOKEN:-}" ] && ! grep -qs '^ *token *=' "$HOME/.sentryclirc"; then
  skip "no auth token (set SENTRY_AUTH_TOKEN or run \`sentry-cli login\`)."
fi

echo "▸ Uploading debug symbols to Sentry ($ORG/$PROJECT)…"
sentry-cli debug-files upload --org "$ORG" --project "$PROJECT" --include-sources --wait "$ARCHIVE/dSYMs" \
  || skip "the upload to $ORG/$PROJECT failed (see above)."
