#!/usr/bin/env bash
# Publishes Taskeni for Windows: takes the installers the "Desktop (Windows)" workflow built for a
# commit, signs them for the Tauri updater on this Mac, writes latest.json (the updater feed, which the
# download page can read too) and the winget manifest, and with --publish uploads to Vercel Blob
# (store taskeni-downloads), like apple/scripts/release-mac.sh:
#
#   windows/b<build>/Taskeni-<version>-Setup.exe   NSIS, per-user install (what the download page offers)
#   windows/b<build>/Taskeni-<version>.msi         MSI, per-machine install (IT deployment)
#   windows/latest.json                            updater feed + download pointer (overwritten, cached 60 s)
#
#   desktop/scripts/release-windows.sh                    prepare into desktop/build/windows (nothing is published)
#   desktop/scripts/release-windows.sh --publish          …then upload
#   options: --ref <commit> (default origin/main) or --run <workflow run id>, --notes notes.md
#
# The installers are not code-signed (no Windows certificate yet), so SmartScreen warns on first run.
# Needs: gh (signed in), the updater key ~/.tauri/taskeni-updater.key with its password in the login
# Keychain (service taskeni-tauri-updater, account taskeni), npm ci in desktop/, and for --publish the
# Vercel CLI plus BLOB_READ_WRITE_TOKEN in the repository's .env.local (vercel env pull).
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT="$(pwd)"

PUBLISH=0; REF="origin/main"; RUN=""; NOTES=""
while [ $# -gt 0 ]; do
  case "$1" in
    --publish) PUBLISH=1 ;;
    --ref) REF="$2"; shift ;;
    --run) RUN="$2"; shift ;;
    --notes) NOTES="$2"; shift ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done

WORKFLOW="desktop-windows.yml"
KEY="$HOME/.tauri/taskeni-updater.key"
BLOB_STORE_URL="https://99hjnor5vkdn6n82.public.blob.vercel-storage.com"
OUT="desktop/build/windows"

[ -f "$KEY" ] || { echo "No updater key at $KEY (see HANDOFF.md section 7)." >&2; exit 1; }
[ -x desktop/node_modules/.bin/tauri ] || (cd desktop && npm ci --silent)

git fetch -q origin
if [ -n "$RUN" ]; then
  SHA="$(gh run view "$RUN" --json headSha -q .headSha)"
else
  SHA="$(git rev-parse "$REF")"
  RUN="$(gh run list --workflow "$WORKFLOW" --commit "$SHA" --status success -L 1 --json databaseId -q '.[0].databaseId')"
  [ -n "$RUN" ] || { echo "No successful $WORKFLOW run for $SHA yet (gh run list --workflow $WORKFLOW)." >&2; exit 1; }
fi
# The version and build number of the commit that was built, not of this checkout.
VERSION="$(git show "$SHA:VERSION" | tr -d '[:space:]')"
# SemVer without the PATCH padding (1.3.07 -> 1.3.7), as the installers and the updater write it.
SEMVER="$(echo "$VERSION" | sed -E 's/^([0-9]+)\.([0-9]+)\.0*([0-9]+)$/\1.\2.\3/')"
echo "$SEMVER" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "VERSION \"$VERSION\" isn't MAJOR.UPDATE.PATCH." >&2; exit 1; }
BUILD="$(git rev-list --count "$SHA")"
echo "▸ Taskeni for Windows $VERSION (build $BUILD, ${SHA:0:7}, run $RUN)"

rm -rf "$OUT" && mkdir -p "$OUT/artifact"
gh run download "$RUN" -n taskeni-windows -D "$OUT/artifact"
[ "$(tr -d '[:space:]' < "$OUT/artifact/commit.txt")" = "$SHA" ] || { echo "The artifact wasn't built from $SHA." >&2; exit 1; }
SRC_EXE="$OUT/artifact/Taskeni_${SEMVER}_x64-setup.exe"
SRC_MSI="$OUT/artifact/Taskeni_${SEMVER}_x64_en-US.msi"
[ -f "$SRC_EXE" ] && [ -f "$SRC_MSI" ] || { ls "$OUT/artifact"; echo "Expected the $SEMVER installers." >&2; exit 1; }

EXE_NAME="Taskeni-$VERSION-Setup.exe"
MSI_NAME="Taskeni-$VERSION.msi"
cp "$SRC_EXE" "$OUT/$EXE_NAME"
cp "$SRC_MSI" "$OUT/$MSI_NAME"

echo "▸ Signing for the updater…"
# The password goes to the CLI through its environment, never the command line.
TAURI_SIGNING_PRIVATE_KEY_PASSWORD="$(security find-generic-password -s taskeni-tauri-updater -a taskeni -w)" \
  bash -c 'for f in "$@"; do desktop/node_modules/.bin/tauri signer sign -f "'"$KEY"'" --app-version "'"$SEMVER"'" "$f" >/dev/null; done' _ \
  "$OUT/$EXE_NAME" "$OUT/$MSI_NAME"

BASE="$BLOB_STORE_URL/windows/b$BUILD"
python3 - "$OUT" "$VERSION" "$SEMVER" "$BUILD" "$SHA" "$BASE" "$EXE_NAME" "$MSI_NAME" "${NOTES:-}" <<'PY'
import hashlib, json, os, sys, datetime
out, version, semver, build, sha, base, exe, msi, notes = sys.argv[1:10]
def info(name):
    path = os.path.join(out, name)
    data = open(path, "rb").read()
    return {"url": f"{base}/{name}", "size": len(data), "sha256": hashlib.sha256(data).hexdigest(),
            "signature": open(path + ".sig").read().strip()}
e, m = info(exe), info(msi)
body = open(notes, encoding="utf-8").read().strip() if notes else f"Taskeni {version}"
feed = {
    # Read by the Tauri updater (version, notes, pub_date, platforms).
    "version": semver,
    "notes": body,
    "pub_date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "platforms": {
        "windows-x86_64": {"url": e["url"], "signature": e["signature"]},
        "windows-x86_64-nsis": {"url": e["url"], "signature": e["signature"]},
        "windows-x86_64-msi": {"url": m["url"], "signature": m["signature"]},
    },
    # For the download page (like mac/latest.json); the updater ignores these.
    "displayVersion": version,
    "build": int(build),
    "commit": sha,
    "exe": {k: e[k] for k in ("url", "size", "sha256")},
    "msi": {k: m[k] for k in ("url", "size", "sha256")},
    "minimumSystemVersion": "10.0.17763",
}
json.dump(feed, open(os.path.join(out, "latest.json"), "w"), indent=2)
open(os.path.join(out, "exe.sha256"), "w").write(e["sha256"].upper())
open(os.path.join(out, "msi.sha256"), "w").write(m["sha256"].upper())
PY

# The winget manifest for this version (the owner submits it to microsoft/winget-pkgs).
WINGET="desktop/packaging/windows/winget/manifests/s/SpaceCherries/Taskeni/$VERSION"
desktop/packaging/windows/winget/make-manifest.sh "$WINGET" "$VERSION" "$SEMVER" \
  "$BASE/$EXE_NAME" "$(cat "$OUT/exe.sha256")" "$BASE/$MSI_NAME" "$(cat "$OUT/msi.sha256")"

echo "✓ $OUT/$EXE_NAME ($(( $(stat -f%z "$OUT/$EXE_NAME") / 1024 / 1024 )) MB), $OUT/$MSI_NAME"
echo "✓ $OUT/latest.json, $WINGET/"

if [ "$PUBLISH" = 1 ]; then
  echo "▸ Publishing to Vercel Blob…"
  # The store's read-write token from the repository's .env.local; never printed. Run from outside
  # the repo so the CLI doesn't also pick up .env.local's OIDC token.
  ENV_FILE="$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir)/../.env.local"
  [ -f "$ROOT/.env.local" ] && ENV_FILE="$ROOT/.env.local"
  TOKEN="$(sed -n 's/^BLOB_READ_WRITE_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "$ENV_FILE" 2>/dev/null)"
  [ -n "$TOKEN" ] || { echo "No BLOB_READ_WRITE_TOKEN in $ENV_FILE (run: vercel env pull)." >&2; exit 1; }
  put() { (cd /tmp && vercel blob put "$@" --rw-token "$TOKEN" --access public --non-interactive >/dev/null); }
  # Installers first (a new folder per build, cached for good), then the feed that points at them.
  put "$ROOT/$OUT/$EXE_NAME" --pathname "windows/b$BUILD/$EXE_NAME" --content-type application/vnd.microsoft.portable-executable
  put "$ROOT/$OUT/$MSI_NAME" --pathname "windows/b$BUILD/$MSI_NAME" --content-type application/x-msi
  put "$ROOT/$OUT/latest.json" --pathname windows/latest.json --allow-overwrite true --cache-control-max-age 60 --content-type application/json
  # The feed is cached for up to a minute; wait until it serves this build.
  for _ in $(seq 1 30); do
    LIVE="$(curl -fsS "$BLOB_STORE_URL/windows/latest.json" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("build"), d["exe"]["url"])' 2>/dev/null || true)"
    [ "${LIVE%% *}" = "$BUILD" ] && break
    sleep 5
  done
  echo "✓ Live: build $LIVE"
fi
