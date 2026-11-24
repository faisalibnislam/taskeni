#!/usr/bin/env bash
# Builds the Flatpak and the Flathub submission folder.
#
#   desktop/scripts/flatpak-linux.sh                 build from the local .deb (build-linux.sh) and
#                                                    write packaging/linux/build/<arch>/taskeni.flatpak
#   desktop/scripts/flatpak-linux.sh --arch x86_64   (default: this machine's arch; x86_64 runs through Rosetta)
#   desktop/scripts/flatpak-linux.sh --flathub       only assemble packaging/linux/build/flathub/: the
#                                                    files for github.com/flathub/flathub (new-pr branch),
#                                                    with the published .deb URLs; nothing is built
#
# Also runs Flathub's linter (flatpak-builder-lint) on the manifest and the AppStream file.
# On macOS it re-runs itself in the Lima VM.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DESKTOP="$(cd "$HERE/.." && pwd)"
ARCH="$(uname -m)"; FLATHUB=0
ARGS=("$@")
while [ $# -gt 0 ]; do
  case "$1" in
    --arch) ARCH="$2"; shift ;;
    --flathub) FLATHUB=1 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done
VM="${TASKENI_LINUX_VM:-taskeni-linux}"
if [ "$(uname -s)" = Darwin ]; then
  [ "$(limactl list --format '{{.Status}}' "$VM" 2>/dev/null)" = Running ] || limactl start "$VM" >/dev/null
  [ "${ARGS[*]-}" = "" ] && ARGS=(--arch aarch64)
  exec limactl shell --workdir "$DESKTOP" "$VM" -- bash "$HERE/flatpak-linux.sh" "${ARGS[@]}"
fi

ID=app.taskeni.Taskeni
SRC="$DESKTOP/packaging/linux"
BUILD="$SRC/build"
STAGE="$BUILD/flathub"
rm -rf "$STAGE" && mkdir -p "$STAGE"
cp "$SRC/flatpak/$ID.yml" "$SRC/flatpak/"*.json "$SRC/$ID.desktop" "$SRC/$ID.metainfo.xml" "$STAGE/"
cp -R "$SRC/icons" "$STAGE/icons"
# Flathub's shared modules (a git submodule in the Flathub repo; a plain copy for local builds).
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/taskeni-linux/shared-modules"
if [ -d "$CACHE/.git" ]; then git -C "$CACHE" pull -q --ff-only || true
else git clone -q --depth 1 https://github.com/flathub/shared-modules.git "$CACHE"; fi
cp -R "$CACHE" "$STAGE/shared-modules"; rm -rf "$STAGE/shared-modules/.git"
cat > "$STAGE/README-submission.md" <<'MD'
Files for the Flathub submission of app.taskeni.Taskeni (see desktop/packaging/linux/README.md,
"Submitting to Flathub"). In the Flathub repo, shared-modules is a git submodule:
`git submodule add https://github.com/flathub/shared-modules.git` instead of this copy.
MD

flatpak --user remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
# Flathub's linter (in the org.flatpak.Builder app).
flatpak --user install -y --noninteractive flathub org.flatpak.Builder >/dev/null
lint() { flatpak run --command=flatpak-builder-lint org.flatpak.Builder "$@" || LINT_FAIL=1; }
LINT_FAIL=0
echo "▸ Linting the manifest and AppStream file…"
lint manifest "$STAGE/$ID.yml"
lint appstream "$STAGE/$ID.metainfo.xml"

if [ "$FLATHUB" = 1 ]; then
  rm -rf "$STAGE/shared-modules"
  echo "✓ $STAGE (lint: $([ $LINT_FAIL = 0 ] && echo clean || echo 'see above'))"
  exit 0
fi

case "$ARCH" in x86_64) DEBARCH=amd64 ;; aarch64) DEBARCH=arm64 ;; *) echo "Unknown arch $ARCH" >&2; exit 1 ;; esac
DEB="$(ls "$BUILD/$ARCH"/*_"$DEBARCH".deb 2>/dev/null | head -1 || true)"
[ -n "$DEB" ] || { echo "No .deb in $BUILD/$ARCH (run build-linux.sh --arch $ARCH first)." >&2; exit 1; }
cp "$DEB" "$STAGE/taskeni.deb"
# The local manifest: the published .deb sources replaced by the one just built.
python3 - "$STAGE/$ID.yml" "$STAGE/$ID.local.yml" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
local = "      - type: file\n        path: taskeni.deb\n"
s = re.sub(r"      # deb sources: begin.*?# deb sources: end\n", local, s, flags=re.S)
open(sys.argv[2], "w").write(s)
PY

echo "▸ Building the Flatpak ($ARCH)…"
cd "$STAGE"
# Flathub's own builder (org.flatpak.Builder), not the distribution's flatpak-builder, so the
# build matches Flathub's (the distro's 1.4 puts CMake libraries in lib64 on arm64, for one).
flatpak run org.flatpak.Builder --user --arch="$ARCH" --install-deps-from=flathub --force-clean --ccache \
  --state-dir="$BUILD/.flatpak-builder" --repo="$BUILD/flatpak-repo" "$BUILD/flatpak-build-$ARCH" "$ID.local.yml"
flatpak build-bundle --arch="$ARCH" --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
  "$BUILD/flatpak-repo" "$BUILD/$ARCH/taskeni.flatpak" "$ID"
echo "▸ Linting the build…"
lint repo "$BUILD/flatpak-repo"
rm -f "$STAGE/taskeni.deb" "$STAGE/$ID.local.yml"
echo "✓ $BUILD/$ARCH/taskeni.flatpak (lint: $([ $LINT_FAIL = 0 ] && echo clean || echo 'see above'))"
