# Flathub pull request: Add app.taskeni.Taskeni

Paste the part below the line as the PR description (PR against the `new-pr` branch of
flathub/flathub, titled `Add app.taskeni.Taskeni`). The files come from
`desktop/scripts/flatpak-linux.sh --flathub` (or `release-linux.sh`, `build/release/store/flathub/`).

---

Adds **Taskeni** (`app.taskeni.Taskeni`), task management for small teams: boards, lists, tables,
a calendar and a timeline, with checklists, time tracking, reminders and comments.

- **Submitted by the developer.** Taskeni is operated by Space Cherries LLC (taskeni.app; www.spacecherries.com), and I submit on its behalf. The app id
  is under our domain; I'll add the verification token at
  `https://taskeni.app/.well-known/org.flathub.VerifiedApps.txt`.
- **Proprietary, packaged from our own release.** The source isn't public, so the manifest
  installs the signed `.deb` we publish for every release (x86_64 and aarch64). As the developer we
  allow Flathub to redistribute it, so it uses plain `file` sources rather than `extra-data`.
  `x-checker-data` follows our release feed, so update PRs come automatically.
- **More than a web wrapper.** The app is a native Tauri (Rust + WebKitGTK) shell around our web
  app with desktop integration a browser tab doesn't have: a tray icon with quick add, boards and
  the running timer; a global quick-add shortcut (GlobalShortcuts portal on Wayland); notifications
  for mentions, assignments and reminders (Notification portal, clicking opens the task);
  `taskeni://` links (sign-in from the browser returns to the app, links open tasks); a launcher
  unread badge; single instance; offline use (recent workspaces open without a connection, edits
  sync later); and sign-in with Google and Apple through the system browser.
- **Permissions** are minimal: network, IPC, Wayland with X11 fallback, DRI, the
  StatusNotifierWatcher for the tray and `xdg-run/tray-icon` so the tray can read the icon
  picture. No filesystem, no other D-Bus names. In-app self-updates are switched off inside
  the Flatpak.
- The tray library is `shared-modules`' libayatana-appindicator module, copied as
  `libayatana-appindicator-gtk3.json` with `-DCMAKE_INSTALL_LIBDIR=lib` added to its CMake modules:
  with the GNOME 51 SDK they otherwise install to `lib64` and libayatana-indicator can't find
  ayatana-ido. Sources, patches and intltool still come from the shared-modules submodule. (Happy
  to send that fix to shared-modules instead.)
- Tested with `flatpak-builder-lint` (manifest, appstream, repo) and run on GNOME (Wayland) and
  X11, x86_64 and aarch64.

A Taskeni account is required (the free plan has no time limit).
