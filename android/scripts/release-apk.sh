#!/usr/bin/env bash
# Publishes the Taskeni Android app (the web-view shell, android/shell) as a direct APK download,
# like apple/scripts/release-mac.sh and desktop/scripts/release-windows.sh. Builds a universal release
# APK signed with the Play upload key (all ABIs, one file), checks it, writes android/latest.json (the
# download page's pointer and the app's own update feed: shell/UpdateCheck.kt), and with --publish
# uploads to Vercel Blob (store taskeni-downloads):
#
#   android/b<build>/Taskeni-<version>.apk   the APK (a new folder per build, cached for good)
#   android/latest.json                      { displayVersion, versionCode, commit, apk {url,size,sha256}, minimumAndroid }
#
#   android/scripts/release-apk.sh             build and prepare into android/build/apk (nothing is published)
#   android/scripts/release-apk.sh --publish   …then upload
#
# Builds the committed checkout (HEAD; the versionCode is its commit count, as for the Play bundle).
# The APK is signed with the upload key, not Play's app signing key, so a sideloaded install can't be
# updated from Google Play (or the other way round) without uninstalling first.
# Needs: the upload key ~/.android-keys/taskeni-upload.jks with its password in the login Keychain
# (item taskeni-upload), JDK 17, the Android SDK, and for --publish the Vercel CLI plus
# BLOB_READ_WRITE_TOKEN in the repository's .env.local (vercel env pull). Secrets are never printed.
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT="$(pwd)"

PUBLISH=0
while [ $# -gt 0 ]; do
  case "$1" in
    --publish) PUBLISH=1 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done

BLOB_STORE_URL="https://99hjnor5vkdn6n82.public.blob.vercel-storage.com"
UPLOAD_CERT_SHA256="52CC431D1955C6F9A68461B093CF50FB370A51EA39EC9B2F03673AADFE82B9EA"
OUT="android/build/apk"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
BUILD_TOOLS="$SDK/build-tools/$(ls "$SDK/build-tools" | sort -V | tail -1)"
export JAVA_HOME="${JAVA_HOME_17:-$(/usr/libexec/java_home -v 17 2>/dev/null || echo /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home)}"
export PATH="$JAVA_HOME/bin:$PATH"  # apksigner runs on java

[ -z "$(git status --porcelain -- android VERSION)" ] || { echo "Commit android/ first: the build number comes from the commit." >&2; exit 1; }
SHA="$(git rev-parse HEAD)"
VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="$(git rev-list --count HEAD)"
git merge-base --is-ancestor HEAD origin/main 2>/dev/null || echo "Note: ${SHA:0:7} isn't on origin/main yet."
echo "▸ Taskeni for Android $VERSION (build $BUILD, ${SHA:0:7})"

echo "▸ Building the release APK…"
# The keystore password goes to Gradle through its environment, never the command line.
(cd android && TASKENI_UPLOAD_PASSWORD="$(security find-generic-password -s taskeni-upload -w)" \
  ./gradlew --no-daemon -q -Dorg.gradle.jvmargs=-Xmx2560m -Pkotlin.compiler.execution.strategy=in-process \
  -PversionCode="$BUILD" :shell:assembleRelease)

SRC="android/shell/build/outputs/apk/release/shell-release.apk"
NAME="Taskeni-$VERSION.apk"
rm -rf "$OUT" && mkdir -p "$OUT"
cp "$SRC" "$OUT/$NAME"

echo "▸ Checking it…"
BADGING="$("$BUILD_TOOLS/aapt2" dump badging "$OUT/$NAME")"
echo "$BADGING" | grep -q "package: name='app.taskeni.android' versionCode='$BUILD' versionName='$VERSION'" \
  || { echo "$BADGING" | head -1; echo "Wrong package, versionCode or versionName." >&2; exit 1; }
CERT="$("$BUILD_TOOLS/apksigner" verify --print-certs "$OUT/$NAME" | sed -n 's/.*certificate SHA-256 digest: //p' | head -1 | tr 'a-f' 'A-F')"
[ "$CERT" = "$UPLOAD_CERT_SHA256" ] || { echo "Not signed with the upload key (got $CERT)." >&2; exit 1; }

BASE="$BLOB_STORE_URL/android/b$BUILD"
python3 - "$OUT" "$VERSION" "$BUILD" "$SHA" "$BASE" "$NAME" <<'PY'
import hashlib, json, os, sys, datetime
out, version, build, sha, base, name = sys.argv[1:7]
data = open(os.path.join(out, name), "rb").read()
feed = {
    "displayVersion": version,
    "versionCode": int(build),
    "commit": sha,
    "pub_date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "apk": {"url": f"{base}/{name}", "size": len(data), "sha256": hashlib.sha256(data).hexdigest()},
    "minimumAndroid": "12",
}
json.dump(feed, open(os.path.join(out, "latest.json"), "w"), indent=2)
print(f"✓ {out}/{name} ({len(data):,} bytes, sha256 {feed['apk']['sha256']})")
PY
echo "✓ $OUT/latest.json"

if [ "$PUBLISH" = 1 ]; then
  echo "▸ Publishing to Vercel Blob…"
  # The store's read-write token from the repository's .env.local; never printed. Run from outside
  # the repo so the CLI doesn't also pick up .env.local's OIDC token.
  ENV_FILE="$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir)/../.env.local"
  [ -f "$ROOT/.env.local" ] && ENV_FILE="$ROOT/.env.local"
  TOKEN="$(sed -n 's/^BLOB_READ_WRITE_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "$ENV_FILE" 2>/dev/null)"
  [ -n "$TOKEN" ] || { echo "No BLOB_READ_WRITE_TOKEN in $ENV_FILE (run: vercel env pull)." >&2; exit 1; }
  put() { (cd /tmp && vercel blob put "$@" --rw-token "$TOKEN" --access public --non-interactive >/dev/null); }
  # The APK first (a new folder per build), then the feed that points at it.
  put "$ROOT/$OUT/$NAME" --pathname "android/b$BUILD/$NAME" --content-type application/vnd.android.package-archive
  put "$ROOT/$OUT/latest.json" --pathname android/latest.json --allow-overwrite true --cache-control-max-age 60 --content-type application/json
  # The feed is cached for up to a minute; wait until it serves this build.
  for _ in $(seq 1 30); do
    LIVE="$(curl -fsS "$BLOB_STORE_URL/android/latest.json" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("versionCode"), d["apk"]["url"])' 2>/dev/null || true)"
    [ "${LIVE%% *}" = "$BUILD" ] && break
    sleep 5
  done
  echo "✓ Live: build $LIVE"
  # The APK itself must download, byte for byte.
  curl -fsS "$BASE/$NAME" | shasum -a 256 | awk '{print "✓ Download sha256 " $1}'
fi
