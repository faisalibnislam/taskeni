#!/usr/bin/env bash
# Builds Taskeni for Linux with the Tauri bundler: AppImage, .deb and .rpm, for x86_64 and aarch64.
# Output: desktop/packaging/linux/build/<arch>/ (git-ignored).
#
#   desktop/scripts/build-linux.sh                    both arches; unsigned (no updater signatures)
#   desktop/scripts/build-linux.sh --arch x86_64      one arch (x86_64 or aarch64)
#   desktop/scripts/build-linux.sh --sign             sign the updater artifacts (.sig files): needs
#                                                     TAURI_SIGNING_PRIVATE_KEY(_PASSWORD) in the env
#   desktop/scripts/build-linux.sh --native           build on this Linux machine, no container (CI)
#   desktop/scripts/build-linux.sh --fast             thin LTO and parallel codegen: minutes instead of
#                                                     ~20 min per arch; for testing, never for releases
#   desktop/scripts/build-linux.sh --src DIR          build another desktop/ folder (testing)
#
# Where it runs:
#   macOS   → re-runs itself in the Lima VM "taskeni-linux" (desktop/scripts/vm-linux.sh creates it),
#             which builds in Ubuntu 22.04 containers: arm64 natively, amd64 through Rosetta.
#   Linux   → builds in the same containers with Docker (or Podman), or with --native on the host.
# Ubuntu 22.04 (glibc 2.35) keeps the packages working on every distro still supported in 2026.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DESKTOP="$(cd "$HERE/.." && pwd)"
ARCHES="x86_64 aarch64"; SIGN=0; NATIVE=0; FAST=0; SRC="$DESKTOP"
ARGS=("$@")
while [ $# -gt 0 ]; do
  case "$1" in
    --arch) ARCHES="$2"; shift ;;
    --sign) SIGN=1 ;;
    --native) NATIVE=1 ;;
    --fast) FAST=1 ;;
    --src) SRC="$(cd "$2" && pwd)"; shift ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done
[ "$ARCHES" = all ] && ARCHES="x86_64 aarch64"
VM="${TASKENI_LINUX_VM:-taskeni-linux}"

if [ "$(uname -s)" = Darwin ]; then
  limactl list -q 2>/dev/null | grep -qx "$VM" || { echo "No Lima VM \"$VM\". Run desktop/scripts/vm-linux.sh first." >&2; exit 1; }
  [ "$(limactl list --format '{{.Status}}' "$VM")" = Running ] || limactl start "$VM" >/dev/null
  # The worktree is mounted at the same path in the VM; signing keys travel as env vars only.
  exec limactl shell --workdir "$DESKTOP" "$VM" -- env \
    TAURI_SIGNING_PRIVATE_KEY="${TAURI_SIGNING_PRIVATE_KEY:-}" \
    TAURI_SIGNING_PRIVATE_KEY_PASSWORD="${TAURI_SIGNING_PRIVATE_KEY_PASSWORD:-}" \
    bash "$HERE/build-linux.sh" "${ARGS[@]}"
fi

OUT_ROOT="$DESKTOP/packaging/linux/build"
if [ "$SIGN" = 1 ]; then
  [ -n "${TAURI_SIGNING_PRIVATE_KEY:-}" ] || { echo "--sign needs TAURI_SIGNING_PRIVATE_KEY." >&2; exit 1; }
  VERSION_ARGS=""
else
  VERSION_ARGS="--no-updater-artifacts"
fi
# The app's version is the repository's VERSION (scripts/version.mjs turns 1.3.07 into 1.3.7).
TASKENI_VERSION="$(tr -d '[:space:]' < "$SRC/../VERSION" 2>/dev/null || true)"

# --fast: Cargo reads these over Cargo.toml's release profile.
PROFILE_ENV=""
[ "$FAST" = 1 ] && PROFILE_ENV="CARGO_PROFILE_RELEASE_LTO=thin CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16"

# The commands that build one arch inside /work/desktop (a copy of the source).
read -r -d '' BUILD <<'SH' || true
set -euo pipefail
rsync -a --delete --exclude node_modules --exclude src-tauri/target --exclude packaging/linux/build "$SRC_DIR/" "$WORK_DIR/"
[ -n "$TASKENI_VERSION" ] && printf '%s\n' "$TASKENI_VERSION" > "$WORK_DIR/../VERSION"
cd "$WORK_DIR"
if [ -f package-lock.json ]; then npm ci --no-audit --no-fund >/dev/null; else npm install --no-audit --no-fund >/dev/null; fi
if [ -f scripts/version.mjs ]; then
  node scripts/version.mjs $VERSION_ARGS > src-tauri/tauri.version.json
else
  echo '{}' > src-tauri/tauri.version.json
fi
env $PROFILE_ENV npx tauri build --bundles appimage,deb,rpm --config src-tauri/tauri.version.json
B=src-tauri/target/release/bundle
rm -rf "${OUT_DIR:?}"/* && cp $B/appimage/*.AppImage* $B/deb/*.deb* $B/rpm/*.rpm* "$OUT_DIR/"
ls -la "$OUT_DIR"
SH

for ARCH in $ARCHES; do
  case "$ARCH" in
    x86_64) PLATFORM=linux/amd64 ;;
    aarch64) PLATFORM=linux/arm64 ;;
    *) echo "Unknown arch $ARCH (x86_64 or aarch64)." >&2; exit 1 ;;
  esac
  # A clean folder each time: the release picks up exactly what this build made.
  OUT="$OUT_ROOT/$ARCH"; rm -rf "$OUT"; mkdir -p "$OUT"
  echo "▸ Building Taskeni for Linux $ARCH…"
  if [ "$NATIVE" = 1 ]; then
    [ "$(uname -m)" = "$ARCH" ] || { echo "--native builds only for this machine's arch ($(uname -m))." >&2; exit 1; }
    # A fixed work folder keeps Cargo's target between runs (and in the CI cache).
    WORK="${TASKENI_LINUX_WORK:-$HOME/.cache/taskeni-linux/desktop}"; mkdir -p "$WORK"
    SRC_DIR="$SRC" WORK_DIR="$WORK" OUT_DIR="$OUT" VERSION_ARGS="$VERSION_ARGS" TASKENI_VERSION="$TASKENI_VERSION" PROFILE_ENV="$PROFILE_ENV" bash -c "$BUILD"
    continue
  fi
  ENGINE="$(command -v docker || command -v podman)" || { echo "Docker or Podman is needed (or pass --native)." >&2; exit 1; }
  IMAGE="taskeni-linux-build:22.04-${PLATFORM#linux/}"
  "$ENGINE" build -q --platform "$PLATFORM" -t "$IMAGE" -f "$HERE/linux-build.Dockerfile" "$HERE" >/dev/null
  # Caches survive between builds: Cargo's registry and target folder, and npm's cache, per arch.
  "$ENGINE" run --rm --platform "$PLATFORM" \
    -v "$SRC:/src:ro" -v "$OUT:/out" \
    -v "taskeni-target-$ARCH:/work/desktop/src-tauri/target" \
    -v "taskeni-cargo-$ARCH:/opt/cargo/registry" -v "taskeni-npm-$ARCH:/root/.npm" \
    -e SRC_DIR=/src -e WORK_DIR=/work/desktop -e OUT_DIR=/out -e VERSION_ARGS="$VERSION_ARGS" -e TASKENI_VERSION="$TASKENI_VERSION" -e PROFILE_ENV="$PROFILE_ENV" \
    -e TAURI_SIGNING_PRIVATE_KEY -e TAURI_SIGNING_PRIVATE_KEY_PASSWORD \
    "$IMAGE" bash -c "$BUILD"
  echo "✓ $OUT"
done
