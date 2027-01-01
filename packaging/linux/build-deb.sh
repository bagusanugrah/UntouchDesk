#!/usr/bin/env bash
set -euo pipefail

# Builds a self-contained Debian/Ubuntu (.deb) package for UntouchDesk Host
# using standard `ar` + `tar` + `xz` (works on Fedora, Ubuntu, Debian, Arch).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
VERSION="${1:-1.0.8}"
ARCH="amd64"
PKG_NAME="untouchdesk-host"
DIST_DIR="$ROOT_DIR/dist"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

STAGE="$WORK_DIR/root"
CTRL="$WORK_DIR/control"
mkdir -p "$STAGE/opt/untouchdesk" \
         "$STAGE/usr/share/applications" \
         "$STAGE/usr/share/icons/hicolor/512x512/apps" \
         "$STAGE/usr/bin" \
         "$CTRL" \
         "$DIST_DIR"

BUNDLE="$ROOT_DIR/host-desktop-flutter/build/linux/x64/release/bundle"
RUST_BIN="$ROOT_DIR/host-rust/target/release/untouchdesk-engine"
SIG_DIR="$ROOT_DIR/signaling-server"

# Copy Flutter Linux release bundle
cp -a "$BUNDLE"/. "$STAGE/opt/untouchdesk/"

# Copy Rust WebRTC host binary (matches HostManager path lookup)
mkdir -p "$STAGE/opt/untouchdesk/host-rust/target/release"
cp -a "$RUST_BIN" "$STAGE/opt/untouchdesk/host-rust/target/release/untouchdesk-engine"
chmod 755 "$STAGE/opt/untouchdesk/host-rust/target/release/untouchdesk-engine"

# Copy local signaling server (for LAN WiFi / zero-internet mode)
mkdir -p "$STAGE/opt/untouchdesk/signaling-server"
cp -a "$SIG_DIR/server.mjs" "$SIG_DIR/package.json" "$STAGE/opt/untouchdesk/signaling-server/"
if [ -d "$SIG_DIR/node_modules" ]; then
  cp -a "$SIG_DIR/node_modules" "$STAGE/opt/untouchdesk/signaling-server/"
  rm -rf "$STAGE/opt/untouchdesk/signaling-server/node_modules/.cache"
fi

# Icons & launcher shortcut
cp "$ROOT_DIR/assets/untouchdesk-ud-512.png" "$STAGE/usr/share/icons/hicolor/512x512/apps/untouchdesk-ud.png"
mkdir -p "$STAGE/opt/untouchdesk/assets"
cp "$ROOT_DIR/assets/untouchdesk-ud-512.png" "$STAGE/opt/untouchdesk/assets/untouchdesk-ud-512.png"

cat > "$STAGE/usr/bin/untouchdesk-host" <<'EOF'
#!/usr/bin/env bash
cd /opt/untouchdesk
exec /opt/untouchdesk/untouchdesk-host "$@"
EOF
chmod 755 "$STAGE/usr/bin/untouchdesk-host"

cat > "$STAGE/usr/share/applications/untouchdesk-host.desktop" <<'EOF'
[Desktop Entry]
Name=UntouchDesk Host
Comment=Kendalikan PC dari HP Android (QR Pairing & WebRTC)
Exec=/usr/bin/untouchdesk-host
Path=/opt/untouchdesk
Icon=untouchdesk-ud
Terminal=false
Type=Application
Categories=Network;RemoteAccess;
EOF

INSTALLED_SIZE="$(du -sk "$STAGE" | awk '{print $1}')"

cat > "$CTRL/control" <<EOF
Package: ${PKG_NAME}
Version: ${VERSION}
Section: net
Priority: optional
Architecture: ${ARCH}
Installed-Size: ${INSTALLED_SIZE}
Depends: libgtk-3-0 | libgtk-3-0t64, gstreamer1.0-tools, gstreamer1.0-plugins-base, gstreamer1.0-plugins-good, gstreamer1.0-plugins-bad, gstreamer1.0-pipewire, nodejs
Recommends: xdotool
Recommends: wl-clipboard, xdg-desktop-portal
Maintainer: Bagus Anugrah <bagus.anugrah71@gmail.com>
Homepage: https://github.com/bagusanugrah/UntouchDesk
Description: UntouchDesk Host - Control your PC from Android with zero touch
 Low-latency PC remote control host powered by Rust, WebRTC, end-to-end
 encrypted signaling, QR pairing, and seamless LAN + Internet fallback.
EOF

cat > "$CTRL/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t /usr/share/icons/hicolor || true
fi
EOF
chmod 755 "$CTRL/postinst"

cat > "$CTRL/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications || true
fi
EOF
chmod 755 "$CTRL/postrm"

# Package Debian ar archive (deterministic order: debian-binary, control.tar.gz, data.tar.xz)
printf '2.0\n' > "$WORK_DIR/debian-binary"
tar --owner=0 --group=0 -czf "$WORK_DIR/control.tar.gz" -C "$CTRL" .
tar --owner=0 --group=0 -cJf "$WORK_DIR/data.tar.xz" -C "$STAGE" .

OUT_DEB="$DIST_DIR/UntouchDesk-Host-${VERSION}-x86_64.deb"
rm -f "$OUT_DEB"
ar rcs "$OUT_DEB" "$WORK_DIR/debian-binary" "$WORK_DIR/control.tar.gz" "$WORK_DIR/data.tar.xz"
ls -lh "$OUT_DEB"
