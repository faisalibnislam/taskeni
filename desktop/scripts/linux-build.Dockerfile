# Build image for the Linux packages (AppImage, .deb, .rpm). Ubuntu 22.04 on purpose: glibc 2.35,
# so the binaries run on Ubuntu 22.04+, Debian 12+, Fedora 36+, openSUSE Leap 15.5+ and Mint 21+.
# Used by desktop/scripts/build-linux.sh (amd64 under Rosetta in the Lima VM, arm64 natively) and
# mirrors the packages installed in .github/workflows/desktop-linux.yml.
FROM ubuntu:22.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential ca-certificates curl wget file git pkg-config rsync xz-utils \
      libssl-dev libxdo-dev libwebkit2gtk-4.1-dev libgtk-3-dev libayatana-appindicator3-dev \
      librsvg2-dev patchelf rpm squashfs-tools desktop-file-utils fuse libfuse2 \
    && curl -fsSL https://deb.nodesource.com/setup_24.x | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && rm -rf /var/lib/apt/lists/*
ENV RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo PATH=/opt/cargo/bin:$PATH
RUN curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable \
    && chmod -R a+rwX /opt/rustup /opt/cargo
# linuxdeploy (used by the Tauri AppImage bundler) runs as an AppImage; without FUSE in a
# container it must extract itself instead.
ENV APPIMAGE_EXTRACT_AND_RUN=1
WORKDIR /work
