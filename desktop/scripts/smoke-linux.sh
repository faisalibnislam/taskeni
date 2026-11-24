#!/usr/bin/env bash
# Smoke-tests the Linux packages in clean containers of real distros: installs the package, starts
# Taskeni on a virtual display, and checks that the window opens, taskeni.app loads, the sign-in
# page shows and the native bridge answers. Takes a screenshot of each run.
#
#   desktop/scripts/smoke-linux.sh                         every format and distro, x86_64
#   desktop/scripts/smoke-linux.sh --arch aarch64          the arm64 packages
#   desktop/scripts/smoke-linux.sh --only deb,appimage     some formats (appimage deb rpm flatpak snap wayland)
#
# Packages come from desktop/packaging/linux/build/<arch>/ (build-linux.sh, flatpak-linux.sh,
# snap-linux.sh). Screenshots and logs go to desktop/packaging/linux/build/smoke/.
# On macOS it re-runs itself in the Lima VM. Containers share the VM's Xvfb display; x86_64
# containers run through Rosetta.
#
# How the checks work: TASKENI_SMOKE_TEST=1 makes the app (platform/linux.rs) post one message
# through the real bridge (window.__TAURI_INTERNALS__.invoke('taskeni_message')) about 20 s after
# start, carrying the page's title, URL and whether a password field is on screen, and the app
# prints it to stderr as "taskeni-smoke: {...}". No message means the window, the page or the
# bridge failed; the screenshot shows which.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DESKTOP="$(cd "$HERE/.." && pwd)"
ARCH=x86_64; ONLY="appimage deb rpm flatpak snap wayland"; WAIT="${SMOKE_WAIT:-40}"
ARGS=("$@")
while [ $# -gt 0 ]; do
  case "$1" in
    --arch) ARCH="$2"; shift ;;
    --only) ONLY="${2//,/ }"; shift ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done
VM="${TASKENI_LINUX_VM:-taskeni-linux}"
if [ "$(uname -s)" = Darwin ]; then
  [ "$(limactl list --format '{{.Status}}' "$VM" 2>/dev/null)" = Running ] || limactl start "$VM" >/dev/null
  exec limactl shell --workdir "$DESKTOP" "$VM" -- bash "$HERE/smoke-linux.sh" "${ARGS[@]}"
fi

PKG="$DESKTOP/packaging/linux/build/$ARCH"
SHOTS="$DESKTOP/packaging/linux/build/smoke"; mkdir -p "$SHOTS"
case "$ARCH" in x86_64) PLATFORM=linux/amd64; DEBARCH=amd64 ;; aarch64) PLATFORM=linux/arm64; DEBARCH=arm64 ;; esac
ENGINE="$(command -v docker || command -v podman)"
RESULTS=()

DISPLAY_NO=99
start_display() {
  pkill -f "Xvfb :$DISPLAY_NO" 2>/dev/null || true
  # A display left over from an earlier run keeps its lock for a moment.
  for _ in $(seq 1 20); do [ -e "/tmp/.X$DISPLAY_NO-lock" ] || break; sleep 0.5; done
  rm -f "/tmp/.X$DISPLAY_NO-lock" "/tmp/.X11-unix/X$DISPLAY_NO"
  Xvfb ":$DISPLAY_NO" -screen 0 1440x900x24 -nolisten tcp -ac >/dev/null 2>&1 &
  XVFB_PID=$!
  for _ in $(seq 1 20); do xdpyinfo -display ":$DISPLAY_NO" >/dev/null 2>&1 && break; sleep 0.5; done
}
stop_display() { kill "$XVFB_PID" 2>/dev/null || true; wait "$XVFB_PID" 2>/dev/null || true; }

# shoot_when_up LOG PNG PID — waits until the app has started (its "taskeni-smoke-env" line; package
# installs come first and take a while), gives the page time to load, then takes the screenshot.
shoot_when_up() {
  local log="$1" png="$2" pid="$3" i
  for i in $(seq 1 300); do
    grep -q '^taskeni-smoke-env' "$log" 2>/dev/null && break
    kill -0 "$pid" 2>/dev/null || return 0
    sleep 1
  done
  sleep $((WAIT - 12))
  import -display ":$DISPLAY_NO" -window root "$png" 2>/dev/null || true
}

# check NAME LOGFILE — reads the smoke line, saves the verdict.
check() {
  local name="$1" log="$2" line verdict
  # Complete lines only (the timeout can cut the last one).
  line="$(grep '^taskeni-smoke: {.*}$' "$log" | tail -1 || true)"
  if [ -z "$line" ]; then verdict="FAIL (no bridge message; see $log)"
  elif grep -q '^taskeni-smoke: {.*"signIn":true.*}$' "$log"; then verdict="PASS"
  else verdict="WARN (bridge answered but no sign-in form): ${line#taskeni-smoke: }"
  fi
  RESULTS+=("$name: $verdict")
  echo "  → $verdict"
}

# run_container NAME IMAGE INSTALL_CMD RUN_CMD
run_container() {
  local name="$1" image="$2" install="$3" run="$4" log="$SHOTS/$1.log"
  echo "▸ $name ($image)"
  start_display
  "$ENGINE" run --rm --platform "$PLATFORM" --name "taskeni-smoke" \
    -v "$PKG:/pkg:ro" -v /tmp/.X11-unix:/tmp/.X11-unix -e DISPLAY=":$DISPLAY_NO" \
    --ipc=host \
    "$image" bash -c "set -e; ($install) >/tmp/install.log 2>&1 || { cat /tmp/install.log; exit 3; }
      useradd -m tester 2>/dev/null || true
      su tester -c 'cd ~ && env DISPLAY=:$DISPLAY_NO TASKENI_SMOKE_TEST=1 APPIMAGE_EXTRACT_AND_RUN=1 NO_AT_BRIDGE=1 ${SMOKE_EXTRA_ENV:-} timeout $WAIT dbus-run-session -- $run' 2>&1 || true" >"$log" 2>&1 &
  local pid=$!
  shoot_when_up "$log" "$SHOTS/$name.png" "$pid"
  wait "$pid" || true
  stop_display
  check "$name" "$log"
}

APPIMAGE="$(cd "$PKG" && ls *.AppImage 2>/dev/null | head -1 || true)"
DEB="$(cd "$PKG" && ls *.deb 2>/dev/null | head -1 || true)"
RPM="$(cd "$PKG" && ls *.rpm 2>/dev/null | head -1 || true)"
APT_BASE="apt-get update -q && DEBIAN_FRONTEND=noninteractive apt-get install -yq dbus dbus-x11 fonts-dejavu-core ca-certificates"

for f in $ONLY; do case "$f" in
appimage)
  [ -n "$APPIMAGE" ] || { RESULTS+=("appimage: SKIP (no AppImage in $PKG)"); continue; }
  # An AppImage brings WebKitGTK and its own copies of most libraries, and expects the base every
  # desktop has (glibc, libGL, fonts, GTK's own dependencies), so each container gets GTK 3 to
  # stand in for a desktop.
  run_container appimage-ubuntu-22.04 ubuntu:22.04 "$APT_BASE libgtk-3-0 libgl1 libegl1 libgpg-error0" "/pkg/$APPIMAGE"
  run_container appimage-debian-13 debian:13 "$APT_BASE libgtk-3-0 libgl1 libegl1 libgpg-error0" "/pkg/$APPIMAGE"
  run_container appimage-fedora fedora:latest "dnf -yq install gtk3 dbus-daemon dbus-tools mesa-libGL mesa-libEGL dejavu-sans-fonts util-linux shadow-utils" "/pkg/$APPIMAGE"
  [ "$ARCH" = x86_64 ] && run_container appimage-arch archlinux:latest "sed -i '/^\\[options\\]/a DisableSandbox' /etc/pacman.conf && pacman -Syu --noconfirm gtk3 dbus mesa ttf-dejavu" "/pkg/$APPIMAGE"
  ;;
deb)
  [ -n "$DEB" ] || { RESULTS+=("deb: SKIP (no .deb in $PKG)"); continue; }
  for img in ubuntu:22.04 ubuntu:24.04 debian:12 debian:13; do
    run_container "deb-${img/:/-}" "$img" "$APT_BASE && DEBIAN_FRONTEND=noninteractive apt-get install -yq /pkg/$DEB" taskeni
  done
  ;;
rpm)
  [ -n "$RPM" ] || { RESULTS+=("rpm: SKIP (no .rpm in $PKG)"); continue; }
  run_container rpm-fedora fedora:latest "dnf -yq install dbus-daemon dbus-tools dejavu-sans-fonts shadow-utils util-linux /pkg/$RPM" taskeni
  # openSUSE's aarch64 WebKitGTK dies with SIGILL on Apple-silicon virtual CPUs (packaging README),
  # so openSUSE is tested on x86_64 only.
  [ "$ARCH" = x86_64 ] && run_container rpm-opensuse-tumbleweed opensuse/tumbleweed "zypper -nq --gpg-auto-import-keys install --allow-unsigned-rpm dbus-1 dbus-1-daemon dbus-1-tools dejavu-fonts shadow util-linux /pkg/$RPM" taskeni
  ;;
flatpak)
  BUNDLE="$PKG/taskeni.flatpak"
  [ -f "$BUNDLE" ] || { RESULTS+=("flatpak: SKIP (no taskeni.flatpak; run flatpak-linux.sh)"); continue; }
  echo "▸ flatpak (this VM, Ubuntu 24.04)"
  flatpak --user install -y --noninteractive --reinstall flathub "$(flatpak --user info --show-runtime "$BUNDLE" 2>/dev/null || echo org.gnome.Platform)" >/dev/null 2>&1 || true
  flatpak --user install -y --noninteractive --reinstall --bundle "$BUNDLE" >/dev/null
  start_display
  DISPLAY=":$DISPLAY_NO" WAYLAND_DISPLAY= timeout "$WAIT" dbus-run-session -- flatpak run --env=TASKENI_SMOKE_TEST=1 app.taskeni.Taskeni >"$SHOTS/flatpak.log" 2>&1 &
  APP=$!; shoot_when_up "$SHOTS/flatpak.log" "$SHOTS/flatpak.png" "$APP"
  wait "$APP" || true; stop_display
  check flatpak "$SHOTS/flatpak.log"
  ;;
snap)
  SNAP_FILE="$(ls "$PKG"/*.snap 2>/dev/null | head -1 || true)"
  [ -n "$SNAP_FILE" ] || { RESULTS+=("snap: SKIP (no .snap; run snap-linux.sh)"); continue; }
  echo "▸ snap (this VM, Ubuntu 24.04)"
  sudo snap install --dangerous "$SNAP_FILE" >/dev/null
  # snapd tracks the app through the user's systemd session, and the snap's GTK asks the desktop
  # portal for settings at start-up, so this runs on the real user bus with a display the portals
  # can use (a private dbus-run-session bus would hide both).
  export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u)/bus"
  systemctl --user is-active --quiet taskeni-xvfb || systemd-run --user --unit=taskeni-xvfb --quiet Xvfb :90 -screen 0 1440x900x24 -ac -nolisten tcp
  sleep 2
  systemctl --user set-environment DISPLAY=:90 XDG_CURRENT_DESKTOP=GNOME
  dbus-update-activation-environment DISPLAY=:90 XDG_CURRENT_DESKTOP=GNOME
  DISPLAY=:90 WAYLAND_DISPLAY= TASKENI_SMOKE_TEST=1 timeout "$WAIT" snap run taskeni >"$SHOTS/snap.log" 2>&1 &
  APP=$!; DISPLAY_SAVED="$DISPLAY_NO"; DISPLAY_NO=90
  shoot_when_up "$SHOTS/snap.log" "$SHOTS/snap.png" "$APP"
  DISPLAY_NO="$DISPLAY_SAVED"
  wait "$APP" || true
  unset DBUS_SESSION_BUS_ADDRESS
  check snap "$SHOTS/snap.log"
  ;;
wayland)
  # The AppImage on a Wayland compositor (Weston nested in Xvfb), with no X11 fallback.
  [ -n "$APPIMAGE" ] && [ "$(uname -m)" = "$ARCH" ] || { RESULTS+=("wayland: SKIP (needs a native-arch AppImage)"); continue; }
  echo "▸ wayland (Weston, this VM)"
  start_display
  export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  DISPLAY=":$DISPLAY_NO" weston --backend=x11-backend.so --socket=taskeni-wl --width=1400 --height=860 >/dev/null 2>&1 &
  WPID=$!; sleep 3
  WAYLAND_DISPLAY=taskeni-wl GDK_BACKEND=wayland DISPLAY= TASKENI_SMOKE_TEST=1 APPIMAGE_EXTRACT_AND_RUN=1 \
    timeout "$WAIT" dbus-run-session -- "$PKG/$APPIMAGE" >"$SHOTS/wayland.log" 2>&1 &
  APP=$!; shoot_when_up "$SHOTS/wayland.log" "$SHOTS/wayland.png" "$APP"
  wait "$APP" 2>/dev/null || true; kill "$WPID" 2>/dev/null || true; wait "$WPID" 2>/dev/null || true; stop_display
  check wayland "$SHOTS/wayland.log"
  ;;
esac; done

echo; echo "Smoke tests ($ARCH):"; printf '  %s\n' "${RESULTS[@]}"
echo "Screenshots and logs: $SHOTS"
printf '%s\n' "${RESULTS[@]}" | grep -q FAIL && exit 1 || exit 0
