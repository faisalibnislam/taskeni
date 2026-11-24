#!/usr/bin/env bash
# Builds, tests and publishes Taskeni for Linux: the AppImage, .deb and .rpm for x86_64 and aarch64,
# and linux/latest.json, which is at once the Tauri updater feed (the endpoint in tauri.conf.json)
# and what the download page and Flathub's update bot read. Then it
# prepares the store builds (the Flatpak manifest for Flathub, the Snaps) for the owner to submit.
#
#   desktop/scripts/release-linux.sh                  build (signed), smoke-test, write build/release/
#   desktop/scripts/release-linux.sh --publish        …then upload to Vercel Blob (store taskeni-downloads):
#                                                     linux/b<build>/<files> and linux/latest.json
#   desktop/scripts/release-linux.sh --skip-smoke     don't run smoke-linux.sh (not with --publish)
#   desktop/scripts/release-linux.sh --skip-build     reuse the signed packages already in build/<arch>/
#   desktop/scripts/release-linux.sh --smoke-arch aarch64   smoke-test only these arches (one already passed)
#   desktop/scripts/release-linux.sh --publish-only   upload what the last run built, tested and wrote in
#                                                     build/release/ (after a run that couldn't upload)
#   desktop/scripts/release-linux.sh --screenshots    also upload packaging/linux/screenshots/*.png to
#                                                     linux/screenshots/ (the AppStream screenshots)
#
# Options: --version 1.3.07 (default: ../VERSION), --arch x86_64 (default: both).
#
# Needs: the Lima VM (vm-linux.sh) on a Mac; the Tauri updater signing key (see "Signing key"
# below; never printed); for --publish the Vercel CLI and BLOB_READ_WRITE_TOKEN in the repo's
# .env.local, like apple/scripts/release-mac.sh. The build number is the commit count.
#
# Afterwards, commit the two files this script updates (the AppStream <release> list and the
# Flathub manifest's .deb URLs), and hand the owner build/release/store/ (see packaging/linux/README.md).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DESKTOP="$(cd "$HERE/.." && pwd)"
REPO="$(cd "$DESKTOP/.." && pwd)"
PUBLISH=0; PUBLISH_ONLY=0; SMOKE=1; SHOTS=0; BUILD=1; VERSION=""; ARCHES="x86_64 aarch64"; SMOKE_ARCHES=""
while [ $# -gt 0 ]; do
  case "$1" in
    --publish) PUBLISH=1 ;;
    --publish-only) PUBLISH=1; PUBLISH_ONLY=1 ;;
    --skip-smoke) SMOKE=0 ;;
    --skip-build) BUILD=0 ;;
    --smoke-arch) SMOKE_ARCHES="$2"; shift ;;
    --screenshots) SHOTS=1 ;;
    --version) VERSION="$2"; shift ;;
    --arch) ARCHES="$2"; shift ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done
[ "$PUBLISH" = 1 ] && [ "$SMOKE" = 0 ] && { echo "--publish needs the smoke tests." >&2; exit 1; }

[ -n "$VERSION" ] || VERSION="$(tr -d '[:space:]' < "$REPO/VERSION")"
echo "$VERSION" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0[0-9]|[1-9][0-9]+)$' || { echo "Version \"$VERSION\" isn't MAJOR.UPDATE.PATCH." >&2; exit 1; }
# Tauri, dpkg, rpm and the updater need SemVer: 1.3.07 → 1.3.7 (same order for every version).
SEMVER="$(echo "$VERSION" | awk -F. '{printf "%d.%d.%d", $1, $2, $3}')"
BUILD_NUMBER="$(git -C "$REPO" rev-list --count HEAD)"
BLOB_STORE_URL="https://99hjnor5vkdn6n82.public.blob.vercel-storage.com"
BASE_URL="$BLOB_STORE_URL/linux/b$BUILD_NUMBER"
PKG="$DESKTOP/packaging/linux"
OUT="$PKG/build/release"
if [ "$PUBLISH_ONLY" = 1 ]; then
  [ -f "$OUT/latest.json" ] && [ -d "$OUT/files" ] || { echo "Nothing in $OUT to publish." >&2; exit 1; }
  # The build number is the one the files were made for (it's in their URLs).
  BUILD_NUMBER="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['build'])" "$OUT/latest.json")"
  echo "▸ Publishing the release in $OUT (build $BUILD_NUMBER)"
else
rm -rf "$OUT" && mkdir -p "$OUT/files" "$OUT/store"
echo "▸ Taskeni $VERSION for Linux (build $BUILD_NUMBER)"

# ── Signing key ────────────────────────────────────────────────────────────────────────────────
# The Tauri updater key (minisign) that the desktop core's tauri.conf.json pubkey matches. The
# private key file lives outside the repo; its password is in the login Keychain. Overridable with
# TAURI_SIGNING_PRIVATE_KEY / TAURI_SIGNING_PRIVATE_KEY_PASSWORD in the environment.
KEY_FILE="${TAURI_KEY_FILE:-$HOME/.tauri/taskeni-updater.key}"
KEY_ITEM="${TAURI_KEY_KEYCHAIN_ITEM:-taskeni-tauri-updater}"
if [ -z "${TAURI_SIGNING_PRIVATE_KEY:-}" ]; then
  [ -f "$KEY_FILE" ] || { echo "No updater key at $KEY_FILE (set TAURI_KEY_FILE or TAURI_SIGNING_PRIVATE_KEY)." >&2; exit 1; }
  TAURI_SIGNING_PRIVATE_KEY="$(cat "$KEY_FILE")"
fi
if [ -z "${TAURI_SIGNING_PRIVATE_KEY_PASSWORD+x}" ] && [ "$(uname -s)" = Darwin ]; then
  TAURI_SIGNING_PRIVATE_KEY_PASSWORD="$(security find-generic-password -s "$KEY_ITEM" -w 2>/dev/null || true)"
fi
export TAURI_SIGNING_PRIVATE_KEY TAURI_SIGNING_PRIVATE_KEY_PASSWORD

# ── Build and test ─────────────────────────────────────────────────────────────────────────────
if [ "$BUILD" = 1 ]; then
  # Both arches at once: each spends most of its time in one single-threaded LTO link.
  PIDS=()
  for ARCH in $ARCHES; do
    "$HERE/build-linux.sh" --sign --arch "$ARCH" > "$OUT/build-$ARCH.log" 2>&1 &
    PIDS+=($!)
  done
  FAILED=0
  for i in "${!PIDS[@]}"; do wait "${PIDS[$i]}" || FAILED=1; done
  [ "$FAILED" = 0 ] || { echo "A build failed; see $OUT/build-*.log" >&2; tail -20 "$OUT"/build-*.log >&2; exit 1; }
  echo "✓ Built and signed: $ARCHES"
fi
# Every package's updater signature must verify against the public key the installed apps carry.
python3 -c "import json,base64,sys; print(base64.b64decode(json.load(open(sys.argv[1]))['plugins']['updater']['pubkey']).decode())" \
  "$DESKTOP/src-tauri/tauri.conf.json" > "$PKG/build/taskeni-updater.pub"
VERIFY='set -e; command -v minisign >/dev/null || sudo DEBIAN_FRONTEND=noninteractive apt-get install -yq minisign >/dev/null
for f in "$@"; do base64 -d "$f.sig" > /tmp/taskeni-update.sig; minisign -Vqm "$f" -x /tmp/taskeni-update.sig -p taskeni-updater.pub; echo "  signature OK: ${f##*/}"; done'
FILES=(); for ARCH in $ARCHES; do for f in "$PKG/build/$ARCH"/*.AppImage "$PKG/build/$ARCH"/*.deb "$PKG/build/$ARCH"/*.rpm; do FILES+=("${f#$PKG/build/}"); done; done
if [ "$(uname -s)" = Darwin ]; then
  limactl shell --workdir "$PKG/build" "${TASKENI_LINUX_VM:-taskeni-linux}" -- bash -c "$VERIFY" verify "${FILES[@]}"
else
  (cd "$PKG/build" && bash -c "$VERIFY" verify "${FILES[@]}")
fi

if [ "$SMOKE" = 1 ]; then
  for ARCH in ${SMOKE_ARCHES:-$ARCHES}; do "$HERE/smoke-linux.sh" --arch "$ARCH" --only appimage,deb,rpm; done
fi

# ── Collect, checksum, write the feeds ─────────────────────────────────────────────────────────
NOTES_MD="$OUT/notes.md"
python3 - "$REPO/src/site/content/changelog.ts" "$VERSION" > "$NOTES_MD" <<'PY'
import re, sys
src, version = open(sys.argv[1], encoding="utf-8").read(), sys.argv[2]
m = re.search(r'version:\s*"' + re.escape(version) + r'".*?title:\s*"((?:[^"\\]|\\.)*)".*?body:\s*`(.*?)`', src, re.S)
if m:
    print(m.group(1)); print(); print(m.group(2).strip())
else:
    print(f"Taskeni {version}")
PY

python3 - "$PKG/build" "$OUT" "$ARCHES" "$VERSION" "$SEMVER" "$BUILD_NUMBER" "$BASE_URL" "$NOTES_MD" <<'PY'
import hashlib, json, os, shutil, sys, datetime, glob
build, out, arches, version, semver, buildno, base, notes_path = sys.argv[1:9]
notes = open(notes_path, encoding="utf-8").read().strip()
now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
debarch = {"x86_64": "amd64", "aarch64": "arm64"}
# Public file names: one scheme for every arch, with the version people see.
def names(arch):
    return {
        "appimage": f"Taskeni-{version}-{arch}.AppImage",
        "deb": f"taskeni_{version}_{debarch[arch]}.deb",
        "rpm": f"taskeni-{version}.{arch}.rpm",
    }
pattern = {"appimage": "*.AppImage", "deb": "*.deb", "rpm": "*.rpm"}
# One file: the Tauri updater reads version/notes/pub_date/platforms (SemVer, signatures) and
# ignores the rest; the download page and Flathub's x-checker read displayVersion and packages.
latest = {"version": semver, "notes": notes, "pub_date": now, "platforms": {},
          "displayVersion": version, "build": int(buildno), "publishedAt": now,
          "packages": {"appimage": {}, "deb": {}, "rpm": {}},
          "stores": {"flathub": "https://flathub.org/apps/app.taskeni.Taskeni", "snap": "https://snapcraft.io/taskeni"}}
updater = latest
for arch in arches.split():
    for kind, public in names(arch).items():
        found = [f for f in glob.glob(os.path.join(build, arch, pattern[kind]))]
        if len(found) != 1:
            sys.exit(f"Expected one {kind} in {build}/{arch}, found {len(found)}")
        src = found[0]
        sig = open(src + ".sig").read().strip() if os.path.exists(src + ".sig") else None
        if not sig:
            sys.exit(f"{src} has no updater signature (.sig): was the build signed?")
        dst = os.path.join(out, "files", public)
        shutil.copyfile(src, dst)
        open(dst + ".sig", "w").write(sig)
        data = open(dst, "rb").read()
        url = f"{base}/{public}"
        latest["packages"][kind][arch] = {"url": url, "size": len(data), "sha256": hashlib.sha256(data).hexdigest()}
        updater["platforms"][f"linux-{arch}-{kind}"] = {"url": url, "signature": sig}
    # Older updater versions and unknown bundle types fall back to the AppImage.
    updater["platforms"][f"linux-{arch}"] = updater["platforms"][f"linux-{arch}-appimage"]
json.dump(latest, open(os.path.join(out, "latest.json"), "w"), indent=2)
with open(os.path.join(out, "files", "SHA256SUMS"), "w") as f:
    for arch in arches.split():
        for kind, public in names(arch).items():
            f.write(f"{latest['packages'][kind][arch]['sha256']}  {public}\n")
print("✓ latest.json (updater feed + download pointer), SHA256SUMS")
PY

# ── AppStream release entry and the Flathub manifest ───────────────────────────────────────────
python3 - "$PKG/app.taskeni.Taskeni.metainfo.xml" "$PKG/flatpak/app.taskeni.Taskeni.yml" "$OUT/latest.json" "$NOTES_MD" <<'PY'
import html, json, re, sys, datetime
meta_path, manifest_path, latest_path, notes_path = sys.argv[1:5]
latest = json.load(open(latest_path))
version, date = latest["displayVersion"], latest["publishedAt"][:10]
title = open(notes_path, encoding="utf-8").readline().strip() or f"Taskeni {version}"
meta = open(meta_path, encoding="utf-8").read()
if f'<release version="{version}"' not in meta:
    entry = (f'    <release version="{version}" date="{date}" type="stable">\n'
             f'      <description>\n        <p>{html.escape(title)}</p>\n      </description>\n'
             f'      <url type="details">https://taskeni.app/changelog</url>\n    </release>\n')
    meta = meta.replace("    <!-- release-linux.sh: releases -->\n", "    <!-- release-linux.sh: releases -->\n" + entry, 1)
    open(meta_path, "w", encoding="utf-8").write(meta)
man = open(manifest_path, encoding="utf-8").read()
for arch in ("x86_64", "aarch64"):
    p = latest["packages"]["deb"].get(arch)
    if not p: continue
    man = re.sub(r"(only-arches: \[" + arch + r"\]\n\s+dest-filename: taskeni\.deb\n\s+url: )\S+(\n\s+sha256: )\S+",
                 lambda m: m.group(1) + p["url"] + m.group(2) + p["sha256"], man)
open(manifest_path, "w", encoding="utf-8").write(man)
print(f"✓ AppStream release {version} ({date}); Flathub manifest points at build {latest['build']}")
PY

# ── Store builds for the owner ─────────────────────────────────────────────────────────────────
"$HERE/flatpak-linux.sh" --flathub
cp -R "$PKG/build/flathub" "$OUT/store/flathub"
for ARCH in $ARCHES; do
  "$HERE/snap-linux.sh" --arch "$ARCH"
  cp "$PKG/build/$ARCH"/*.snap "$OUT/store/"
done

ls -la "$OUT/files" "$OUT/store"
fi

if [ "$PUBLISH" = 1 ]; then
  echo "▸ Publishing to Vercel Blob…"
  # The repository's .env.local; in a git worktree, the main checkout's.
  ENV_FILE="$REPO/.env.local"
  [ -f "$ENV_FILE" ] || ENV_FILE="$(cd "$(git -C "$REPO" rev-parse --path-format=absolute --git-common-dir)/.." && pwd)/.env.local"
  TOKEN="$(sed -n 's/^BLOB_READ_WRITE_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "$ENV_FILE" 2>/dev/null)"
  [ -n "$TOKEN" ] || { echo "No BLOB_READ_WRITE_TOKEN in $ENV_FILE (run: vercel env pull)." >&2; exit 1; }
  # Run from outside the repo so the CLI doesn't also pick up .env.local's OIDC token.
  put() { (cd /tmp && vercel blob put "$@" --rw-token "$TOKEN" --access public --non-interactive >/dev/null); }
  # The files first (a new folder per build, cached for good); then the feeds, overwritten and
  # cached briefly, so no feed ever points at a file that isn't there yet.
  for f in "$OUT/files"/*; do
    name="$(basename "$f")"
    case "$name" in
      *.AppImage) type=application/vnd.appimage ;;
      *.deb) type=application/vnd.debian.binary-package ;;
      *.rpm) type=application/x-rpm ;;
      *) type="text/plain; charset=utf-8" ;;
    esac
    put "$f" --pathname "linux/b$BUILD_NUMBER/$name" --content-type "$type"
    echo "  ✓ linux/b$BUILD_NUMBER/$name"
  done
  if [ "$SHOTS" = 1 ]; then
    for f in "$PKG/screenshots"/*.png; do
      put "$f" --pathname "linux/screenshots/$(basename "$f")" --allow-overwrite true --content-type image/png
    done
  fi
  put "$OUT/latest.json" --pathname linux/latest.json --allow-overwrite true --cache-control-max-age 60 --content-type application/json
  echo "✓ Live: $BLOB_STORE_URL/linux/latest.json (updater feed and download pointer)"
fi
echo "Next: commit packaging/linux/app.taskeni.Taskeni.metainfo.xml and flatpak/app.taskeni.Taskeni.yml;"
echo "      store builds for the owner are in $OUT/store (packaging/linux/README.md has the steps)."
