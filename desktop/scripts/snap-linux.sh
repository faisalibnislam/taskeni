#!/usr/bin/env bash
# Builds the Snap from the .deb that build-linux.sh made.
#
#   desktop/scripts/snap-linux.sh                    this machine's arch, into packaging/linux/build/<arch>/
#   desktop/scripts/snap-linux.sh --arch x86_64      (x86_64 builds in an amd64 LXD container via Rosetta)
#
# Uses snapcraft with LXD (desktop/scripts/vm-linux.sh installs both). The version comes from
# ../VERSION. On macOS it re-runs itself in the Lima VM.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DESKTOP="$(cd "$HERE/.." && pwd)"
ARCH="$(uname -m)"
ARGS=("$@")
while [ $# -gt 0 ]; do
  case "$1" in
    --arch) ARCH="$2"; shift ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done
VM="${TASKENI_LINUX_VM:-taskeni-linux}"
if [ "$(uname -s)" = Darwin ]; then
  [ "$(limactl list --format '{{.Status}}' "$VM" 2>/dev/null)" = Running ] || limactl start "$VM" >/dev/null
  [ "${ARGS[*]-}" = "" ] && ARGS=(--arch aarch64)
  exec limactl shell --workdir "$DESKTOP" "$VM" -- bash "$HERE/snap-linux.sh" "${ARGS[@]}"
fi

case "$ARCH" in x86_64) SNAPARCH=amd64 ;; aarch64) SNAPARCH=arm64 ;; *) echo "Unknown arch $ARCH" >&2; exit 1 ;; esac
SRC="$DESKTOP/packaging/linux"
BUILD="$SRC/build"
DEB="$(ls "$BUILD/$ARCH"/*_"$SNAPARCH".deb 2>/dev/null | head -1 || true)"
[ -n "$DEB" ] || { echo "No .deb in $BUILD/$ARCH (run build-linux.sh --arch $ARCH first)." >&2; exit 1; }
VERSION="$(tr -d '[:space:]' < "$DESKTOP/../VERSION")"

# snapcraft needs its project on a local disk (LXD can't mount the VM's virtiofs share).
STAGE="$HOME/.cache/taskeni-linux/snap"
rm -rf "$STAGE" && mkdir -p "$STAGE/snap"
sed "s/^version: .*/version: '$VERSION'/" "$SRC/snap/snapcraft.yaml" > "$STAGE/snap/snapcraft.yaml"
cp "$SRC/app.taskeni.Taskeni.desktop" "$STAGE/"
cp -R "$SRC/icons" "$STAGE/icons"
cp "$DEB" "$STAGE/taskeni-$SNAPARCH.deb"

# Docker's firewall drops forwarded traffic, which cuts LXD's build containers off the network.
if command -v iptables >/dev/null && sudo -n iptables -L DOCKER-USER >/dev/null 2>&1; then
  sudo iptables -C DOCKER-USER -i lxdbr0 -j ACCEPT 2>/dev/null || sudo iptables -I DOCKER-USER -i lxdbr0 -j ACCEPT
  sudo iptables -C DOCKER-USER -o lxdbr0 -j ACCEPT 2>/dev/null || sudo iptables -I DOCKER-USER -o lxdbr0 -j ACCEPT
fi

echo "▸ Building the Snap ($SNAPARCH, Taskeni $VERSION)…"
cd "$STAGE"
# Start from nothing: snapcraft keeps each part's state in its LXD instance and would otherwise
# reuse the previous .deb (same file name) instead of this one.
snapcraft clean --use-lxd
snapcraft pack --build-for="$SNAPARCH" --use-lxd -o "taskeni_${VERSION}_$SNAPARCH.snap"
mkdir -p "$BUILD/$ARCH" && rm -f "$BUILD/$ARCH"/*.snap
cp "taskeni_${VERSION}_$SNAPARCH.snap" "$BUILD/$ARCH/"
echo "▸ Reviewing the snap (review-tools)…"
if command -v snap-review >/dev/null || snap list review-tools >/dev/null 2>&1; then
  /snap/bin/review-tools.snap-review "$BUILD/$ARCH/taskeni_${VERSION}_$SNAPARCH.snap" || true
fi
echo "✓ $BUILD/$ARCH/taskeni_${VERSION}_$SNAPARCH.snap"
