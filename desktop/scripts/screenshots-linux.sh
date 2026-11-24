#!/usr/bin/env bash
# Takes the AppStream / Snap Store screenshots in the Linux app itself: the AppImage on a virtual
# display, pointed at the web app's public demo (app.taskeni.app/demo: the real app on sample
# data, no account), whose tour walks through Home, a board, its timeline, a task, My tasks and a
# table. A frame every 2 s, in light and (attempted) dark; pick four for the listing and copy them
# to desktop/packaging/linux/screenshots/ as 1-board.png, 2-home.png, 3-task.png, 4-timeline.png
# (release-linux.sh --screenshots uploads them). Dark: WebKitGTK only reports prefers-color-scheme
# dark through the desktop's settings portal, which this bare display doesn't have.
#
#   desktop/scripts/screenshots-linux.sh            frames into packaging/linux/build/screens/
#
# On macOS it re-runs itself in the Lima VM (the VM's own architecture).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DESKTOP="$(cd "$HERE/.." && pwd)"
VM="${TASKENI_LINUX_VM:-taskeni-linux}"
if [ "$(uname -s)" = Darwin ]; then
  [ "$(limactl list --format '{{.Status}}' "$VM" 2>/dev/null)" = Running ] || limactl start "$VM" >/dev/null
  exec limactl shell --workdir "$DESKTOP" "$VM" -- bash "$HERE/screenshots-linux.sh" "$@"
fi

ARCH="$(uname -m)"
APPIMAGE="$(ls "$DESKTOP/packaging/linux/build/$ARCH"/*.AppImage | head -1)"
OUT="$DESKTOP/packaging/linux/build/screens"
rm -rf "$OUT" && mkdir -p "$OUT"
# The window's own size (1280×820, lib.rs), so the screen is the window.
W=1280; H=820; D=:96

for theme in light dark; do
  Xvfb "$D" -screen 0 "${W}x${H}x24" -nolisten tcp -ac >/dev/null 2>&1 &
  XVFB=$!; sleep 1
  # A fresh profile each time: no saved window position, no stored session.
  HOME_DIR="$(mktemp -d)"
  # The AppImage's GTK hook takes its theme from APPIMAGE_GTK_THEME; WebKit's prefers-color-scheme
  # follows GTK's prefer-dark setting.
  GTK="Adwaita:light"; DARK=0
  [ "$theme" = dark ] && { GTK="Adwaita:dark"; DARK=1; }
  mkdir -p "$HOME_DIR/.config/gtk-3.0"
  printf '[Settings]\ngtk-application-prefer-dark-theme=%s\n' "$DARK" > "$HOME_DIR/.config/gtk-3.0/settings.ini"
  HOME="$HOME_DIR" XDG_CONFIG_HOME="$HOME_DIR/.config" DISPLAY="$D" WAYLAND_DISPLAY= APPIMAGE_GTK_THEME="$GTK" APPIMAGE_EXTRACT_AND_RUN=1 \
    TASKENI_APP_URL="https://app.taskeni.app/demo" \
    timeout 70 dbus-run-session -- "$APPIMAGE" >"$OUT/$theme.log" 2>&1 &
  APP=$!
  sleep 12   # start-up and the demo's first load
  for i in $(seq -w 1 24); do
    import -display "$D" -window root "$OUT/$theme-$i.png" 2>/dev/null || true
    sleep 2
  done
  kill "$APP" 2>/dev/null || true; wait "$APP" 2>/dev/null || true
  kill "$XVFB" 2>/dev/null || true; wait "$XVFB" 2>/dev/null || true
  rm -rf "$HOME_DIR"
done
# A contact sheet to choose from.
montage "$OUT"/light-*.png "$OUT"/dark-*.png -tile 6x -geometry 320x205+4+4 -label '%t' "$OUT/contact.jpg" 2>/dev/null || true
echo "✓ $OUT (contact sheet: contact.jpg)"
