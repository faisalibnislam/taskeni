# Taskeni for Linux

The Tauri desktop app (`desktop/`, shared with Windows) on Linux: a WebKitGTK window that loads
taskeni.app, with a tray icon, global quick add, notifications, `taskeni://` links, single instance
and self-updates. Linux-only code is `desktop/src-tauri/src/platform/linux.rs`.

| Format | Built by | Goes to | Updates |
| --- | --- | --- | --- |
| AppImage (x86_64, aarch64) | Tauri bundler | taskeni.app/download (Vercel Blob `linux/`) | Tauri updater (in place) |
| .deb (amd64, arm64) | Tauri bundler | same | Tauri updater (`dpkg -i` through pkexec) |
| .rpm (x86_64, aarch64) | Tauri bundler | same | Tauri updater (`rpm -U` through pkexec) |
| Flatpak `app.taskeni.Taskeni` | flatpak-builder, repackaging the .deb | Flathub (the owner submits) | Flathub; in-app updater off |
| Snap `taskeni` | snapcraft, repackaging the .deb | Snap Store (the owner uploads) | Snap Store; in-app updater off |

Everything is built on Ubuntu 22.04 (glibc 2.35), so it runs on Ubuntu 22.04+, Debian 12+,
Fedora, openSUSE, Arch, Mint 21+ and their relatives.

## Files

- `app.taskeni.Taskeni.metainfo.xml`: AppStream (Flathub, Snap, GNOME Software, Discover). The
  release script adds a `<release>` per version from `src/site/content/changelog.ts`.
- `app.taskeni.Taskeni.desktop`: the desktop entry for Flatpak and Snap. `taskeni.desktop.hbs` is
  the same entry as a Tauri template for the .deb, .rpm and AppImage (`bundle.linux.*.desktopTemplate`).
  Both declare `MimeType=x-scheme-handler/taskeni` (deep links) and a "New Task" action.
- `icons/hicolor/`: icons under the app id, made by `desktop/scripts/icons-linux.sh` from
  `public/icons/icon.svg` (with the margin GNOME and Flathub ask for).
- `flatpak/app.taskeni.Taskeni.yml`: the Flathub manifest. Runtime `org.gnome.Platform//51`
  (WebKitGTK 4.1 included), libayatana-appindicator from Flathub's shared-modules for the tray.
  Permissions: network, IPC, Wayland with X11 fallback, GPU, the tray watcher and
  `xdg-run/tray-icon`; notifications, the shortcut and links use portals.
- `snap/snapcraft.yaml`: core24, strict, the `gnome` extension (GTK and WebKitGTK from the
  gnome-46-2404 content snap), plugs `network`, `network-status`, `unity7` (tray), and a session
  D-Bus slot for single instance (`app.taskeni.Taskeni.SingleInstance`).

`tauri.conf.json` (owned by the desktop core) holds the Linux bundle settings:

```json
"identifier": "app.taskeni.Taskeni", "mainBinaryName": "taskeni",
"bundle": {
  "targets": ["appimage", "deb", "rpm", "…Windows targets"],
  "category": "Productivity", "createUpdaterArtifacts": true,
  "linux": {
    "appimage": { "bundleMediaFramework": false },
    "deb": { "section": "utils",
             "desktopTemplate": "../packaging/linux/taskeni.desktop.hbs",
             "files": { "/usr/share/metainfo/app.taskeni.Taskeni.metainfo.xml": "../packaging/linux/app.taskeni.Taskeni.metainfo.xml" } },
    "rpm": { "release": "1",
             "desktopTemplate": "../packaging/linux/taskeni.desktop.hbs",
             "files": { "/usr/share/metainfo/app.taskeni.Taskeni.metainfo.xml": "../packaging/linux/app.taskeni.Taskeni.metainfo.xml" } }
  }
},
"plugins": { "deep-link": { "desktop": { "schemes": ["taskeni"] } } }
```

The bundler adds the package dependencies itself: WebKitGTK 4.1, GTK 3 and
libayatana-appindicator (as package names in the .deb, as library sonames in the .rpm, so the
.rpm installs on Fedora and openSUSE alike).

## Building and testing on a Mac

All scripts are in `desktop/scripts/` and run from macOS (they re-run themselves in the VM):

```bash
desktop/scripts/vm-linux.sh                 # once: Lima VM "taskeni-linux" (Ubuntu 24.04 arm64 + Rosetta)
desktop/scripts/build-linux.sh              # AppImage, .deb, .rpm for x86_64 and aarch64 → packaging/linux/build/<arch>/
desktop/scripts/flatpak-linux.sh            # Flatpak from the local .deb (+ Flathub lint) → build/<arch>/taskeni.flatpak
desktop/scripts/snap-linux.sh               # Snap from the local .deb → build/<arch>/taskeni_<version>_<arch>.snap
desktop/scripts/smoke-linux.sh              # install and run each package on real distros, with screenshots
desktop/scripts/screenshots-linux.sh        # store screenshots: the app on app.taskeni.app/demo (no account)
```

What the tests can't cover here, and why:

- **openSUSE on arm64:** openSUSE's own aarch64 WebKitGTK crashes (SIGILL in JavaScriptCore) on the
  Apple-silicon virtual CPU, before any page loads, even with its JIT off. The same .rpm passes on
  openSUSE Tumbleweed x86_64, and Fedora's arm64 WebKitGTK of the same version works, so this is
  the test machine, not Taskeni.
- **amd64 Snap:** snapd won't install a foreign-architecture snap, so only the arm64 snap is run
  (the amd64 one is the same snapcraft.yaml around the amd64 .deb, which passes).
- **Tray, global shortcut, notification clicks** need a real desktop session (StatusNotifierItem
  host, portals); the smoke tests cover start-up, the window, the page and the bridge.
- The Snap's GTK reads the desktop portal at start-up, so the Snap test runs on the VM user's real
  session bus with a display the portals can use (`xdg-desktop-portal-gtk`); without a working
  portal it waits, as any snapped GTK app would.

`build-linux.sh` builds in Ubuntu 22.04 containers in the VM: arm64 natively, amd64 through
Rosetta. `smoke-linux.sh` installs each package in a clean container (Ubuntu 22.04/24.04, Debian
12/13, Fedora, openSUSE Tumbleweed, Arch for the AppImage), plus the Flatpak and Snap in the VM and
the AppImage on Wayland (Weston). Each run starts Taskeni with `TASKENI_SMOKE_TEST=1`, which makes
the app post the page's title, address and sign-in state through the real bridge; the script
checks that line and keeps a screenshot (`build/smoke/`).

CI: `.github/workflows/desktop-linux.yml` builds x86_64 on `ubuntu-22.04` for every change under
`desktop/`, validates the desktop file and AppStream data, installs the .deb and runs the same smoke
test under Xvfb. arm64 on request (workflow_dispatch).

## Releasing

```bash
desktop/scripts/release-linux.sh            # signed build, smoke tests, feeds, store builds (nothing published)
desktop/scripts/release-linux.sh --publish  # …and upload to Vercel Blob
```

It publishes, in store `taskeni-downloads`:

- `linux/b<build>/Taskeni-<version>-<arch>.AppImage`, `taskeni_<version>_<debarch>.deb`,
  `taskeni-<version>.<arch>.rpm` (each with its `.sig`) and `SHA256SUMS`;
- `linux/latest.json`: both the Tauri updater feed (the core's endpoint `{{target}}/latest.json`:
  SemVer `version`, `platforms` keyed `linux-<arch>-appimage|deb|rpm` plus `linux-<arch>`, with
  signatures) and what the download page and Flathub's update bot read (`displayVersion`, `build`,
  `packages.<appimage|deb|rpm>.<arch>.{url,size,sha256}`).

Before uploading it verifies every package's updater signature against the public key in
`tauri.conf.json` and smoke-tests the AppImage, .deb and .rpm. Then commit the AppStream file and the Flathub manifest it updated. The updater key: the private
key file and its password stay outside the repo (see HANDOFF.md, "Secrets").

Linux distributions can get a feed of their own later (an apt and a dnf repository); today the
.deb and .rpm update through the Tauri updater.

## Submitting to the stores (the owner)

### Flathub (first time)

1. Domain verification: Flathub verifies `app.taskeni.*` through
   `https://taskeni.app/.well-known/org.flathub.VerifiedApps.txt` (the web session adds the token
   Flathub shows after the app is accepted; until then the app shows as unverified).
2. Fork https://github.com/flathub/flathub on GitHub with "Copy the master branch only" **unticked**.
3. ```bash
   git clone --branch=new-pr git@github.com:<you>/flathub.git && cd flathub
   git checkout -b add-taskeni new-pr
   cp -R <repo>/desktop/packaging/linux/build/release/store/flathub/* .   # manifest, .desktop, metainfo, icons
   git submodule add https://github.com/flathub/shared-modules.git
   git add . && git commit -m "Add app.taskeni.Taskeni" && git push -u origin add-taskeni
   ```
4. Open a pull request against **`new-pr`** (not `master`) titled `Add app.taskeni.Taskeni`.
   In the description, say that you are the developer (Space Cherries LLC), that the app is proprietary
   and repackages our own published .deb (so no `extra-data` is needed), and what it adds beyond
   the website: tray with quick add, a global shortcut (portal), notifications (portal), taskeni://
   links, offline use, single instance. Flathub rejects plain web wrappers, so lead with these.
5. Answer the reviewers; when they ask, comment `bot, build`. After merge, Flathub creates
   `flathub/app.taskeni.Taskeni`; later updates come as PRs from the x-checker bot (it reads
   `linux/latest.json`), which you merge.

### Snap Store (first time)

1. Create an Ubuntu One account at https://snapcraft.io and sign in: `snapcraft login`.
2. `snapcraft register taskeni`
3. `snapcraft upload --release=stable desktop/packaging/linux/build/release/store/taskeni_<version>_amd64.snap`
   and the same for `_arm64.snap`.
4. The single-instance D-Bus slot isn't connected automatically: in the Snap Store forum
   (https://forum.snapcraft.io, category "store-requests") ask for auto-connection of
   `taskeni:single-instance` ("own a session bus name for single instance"). Until it's granted,
   people can run `sudo snap connect taskeni:single-instance`; without it a second launch opens a
   second window instead of focusing the first.
5. Listing: at https://snapcraft.io/taskeni/listing set the title, summary and description (from
   the AppStream file), the icon (`icons/hicolor/512x512`), the screenshots
   (`linux/screenshots/*.png` on Blob), category Productivity, website, contact.
