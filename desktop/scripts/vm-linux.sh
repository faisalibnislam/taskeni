#!/usr/bin/env bash
# Creates (or updates) the Lima VM that builds and tests Taskeni for Linux on a Mac.
#
#   desktop/scripts/vm-linux.sh            create "taskeni-linux" if missing, start it, install tools
#   desktop/scripts/vm-linux.sh --shell    open a shell in it
#
# The VM is Ubuntu 24.04 (arm64, Apple Virtualization) with Rosetta, so it also runs x86_64
# containers and binaries at near-native speed. This repo is mounted read-write at the same path.
# Inside: Docker (build containers, other distros for smoke tests), Rust, Node 24, the WebKitGTK
# and AppIndicator dev packages, Xvfb, Weston, Flatpak + flatpak-builder (Flathub remote),
# snapcraft + LXD, AppStream tools. Needs Lima (brew install lima).
set -euo pipefail
VM="${TASKENI_LINUX_VM:-taskeni-linux}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
[ "${1:-}" = --shell ] && exec limactl shell --workdir "$REPO" "$VM"

if ! limactl list -q 2>/dev/null | grep -qx "$VM"; then
  CFG="$(mktemp -t taskeni-linux).yaml"
  cat > "$CFG" <<YAML
base: template:ubuntu-24.04
vmType: vz
cpus: 10
memory: 16GiB
disk: 100GiB
vmOpts:
  vz:
    rosetta:
      enabled: true
      binfmt: true
mounts:
  - location: "$REPO"
    writable: true
YAML
  limactl create --name "$VM" --tty=false "$CFG"
fi
[ "$(limactl list --format '{{.Status}}' "$VM")" = Running ] || limactl start "$VM"

limactl shell "$VM" -- sudo bash -s <<'SH'
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -q >/dev/null
apt-get install -yq build-essential curl wget file pkg-config rsync libssl-dev libxdo-dev \
  libwebkit2gtk-4.1-dev libgtk-3-dev libayatana-appindicator3-dev librsvg2-dev librsvg2-bin patchelf rpm \
  xvfb xdotool x11-utils imagemagick weston dbus-x11 at-spi2-core libnotify-bin \
  flatpak flatpak-builder xdg-desktop-portal-gtk appstream appstream-util desktop-file-utils docker.io squashfs-tools libfuse2t64 jq >/dev/null
usermod -aG docker "${SUDO_USER:-$(logname)}"
snap list snapcraft >/dev/null 2>&1 || snap install snapcraft --classic
snap list lxd >/dev/null 2>&1 || { snap install lxd && lxd init --auto; }
usermod -aG lxd "${SUDO_USER:-$(logname)}"
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
# Rosetta's binfmt rule needs zeros in ELF bytes 8-10, where AppImages keep their "AI\2" marker, so
# x86_64 AppImages (linuxdeploy in the build, Taskeni in the smoke tests) need a rule of their own.
if [ -f /proc/sys/fs/binfmt_misc/rosetta ] && [ ! -f /etc/binfmt.d/rosetta-appimage.conf ]; then
  echo ':rosetta-appimage:M:0:\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x3e\x00:\xff\xff\xff\xff\xff\xfe\xfe\x00\x00\x00\x00\xff\xff\xff\xff\xff\xfe\xff\xff\xff:/mnt/lima-rosetta/rosetta:OCF' > /etc/binfmt.d/rosetta-appimage.conf
  systemctl restart systemd-binfmt
fi
command -v node >/dev/null || { curl -fsSL https://deb.nodesource.com/setup_24.x | bash - >/dev/null; apt-get install -yq nodejs >/dev/null; }
SH
limactl shell "$VM" -- bash -c 'command -v cargo >/dev/null || [ -x ~/.cargo/bin/cargo ] || curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal >/dev/null'
echo "✓ VM $VM ready (desktop/scripts/vm-linux.sh --shell)"
