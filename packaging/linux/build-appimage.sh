#!/usr/bin/env bash
set -euo pipefail

# Builds a universal Linux AppImage for UntouchDesk Host (Arch, Manjaro, NixOS, etc.)
# Uses appimagetool with --appimage-extract-and-run so FUSE is NOT required during build.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
VERSION="${1:-1.0.8}"
DIST_DIR="$ROOT_DIR/dist"
APPIMAGETOOL="${APPIMAGETOOL:-$SCRIPT_DIR/appimagetool-x86_64.AppImage}"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

mkdir -p "$DIST_DIR"

if [ ! -x "$APPIMAGETOOL" ]; then
  echo "Downloading official appimagetool-x86_64.AppImage..."
  curl -fSL "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage" \
    -o "$APPIMAGETOOL"
  chmod +x "$APPIMAGETOOL"
fi

APPDIR="$WORK_DIR/UntouchDesk.AppDir"
mkdir -p "$APPDIR/usr/bin" \
         "$APPDIR/opt/untouchdesk" \
         "$APPDIR/usr/share/icons/hicolor/512x512/apps"

BUNDLE="$ROOT_DIR/host-desktop-flutter/build/linux/x64/release/bundle"
RUST_BIN="$ROOT_DIR/host-rust/target/release/untouchdesk-engine"
SIG_DIR="$ROOT_DIR/signaling-server"

cp -a "$BUNDLE"/. "$APPDIR/opt/untouchdesk/"
mkdir -p "$APPDIR/opt/untouchdesk/host-rust/target/release"
cp -a "$RUST_BIN" "$APPDIR/opt/untouchdesk/host-rust/target/release/untouchdesk-engine"
chmod 755 "$APPDIR/opt/untouchdesk/host-rust/target/release/untouchdesk-engine"

mkdir -p "$APPDIR/opt/untouchdesk/signaling-server"
cp -a "$SIG_DIR/server.mjs" "$SIG_DIR/package.json" "$APPDIR/opt/untouchdesk/signaling-server/"
if [ -d "$SIG_DIR/node_modules" ]; then
  cp -a "$SIG_DIR/node_modules" "$APPDIR/opt/untouchdesk/signaling-server/"
  rm -rf "$APPDIR/opt/untouchdesk/signaling-server/node_modules/.cache"
fi

cp "$ROOT_DIR/assets/untouchdesk-ud-512.png" "$APPDIR/untouchdesk-ud.png"
cp "$ROOT_DIR/assets/untouchdesk-ud-512.png" "$APPDIR/usr/share/icons/hicolor/512x512/apps/untouchdesk-ud.png"
cp "$ROOT_DIR/assets/untouchdesk-ud-512.png" "$APPDIR/.DirIcon"

cat > "$APPDIR/untouchdesk-host.desktop" <<'EOF'
[Desktop Entry]
Name=UntouchDesk Host
Comment=Kendalikan PC dari HP Android (QR Pairing & WebRTC)
Exec=AppRun
Icon=untouchdesk-ud
Terminal=false
Type=Application
Categories=Network;RemoteAccess;
EOF

cat > "$APPDIR/AppRun" <<'EOF'
#!/usr/bin/env bash
set -u

HERE="$(dirname "$(readlink -f "$0")")"

# Include common user binary paths (e.g. nvm, cargo, ~/.local/bin)
export PATH="$HOME/.local/bin:$PATH"
if ! command -v node >/dev/null 2>&1 && [ -d "$HOME/.nvm/versions/node" ]; then
  NODE_DIR="$(ls -1d "$HOME/.nvm/versions/node"/* 2>/dev/null | sort -V | tail -n 1)"
  [ -n "$NODE_DIR" ] && export PATH="$NODE_DIR/bin:$PATH"
fi

check_missing_deps() {
  MISSING=()
  command -v gst-launch-1.0 >/dev/null 2>&1 || MISSING+=("gstreamer")
  command -v gst-inspect-1.0 >/dev/null 2>&1 || MISSING+=("gstreamer-tools")
  if command -v gst-inspect-1.0 >/dev/null 2>&1; then
    gst-inspect-1.0 pipewiresrc >/dev/null 2>&1 || MISSING+=("pipewiresrc")
    gst-inspect-1.0 h264parse >/dev/null 2>&1 || MISSING+=("h264parse")
    gst-inspect-1.0 rtph264pay >/dev/null 2>&1 || MISSING+=("rtph264pay")
    if ! gst-inspect-1.0 vah264enc >/dev/null 2>&1 \
      && ! gst-inspect-1.0 vaapih264enc >/dev/null 2>&1 \
      && ! gst-inspect-1.0 openh264enc >/dev/null 2>&1; then
      MISSING+=("h264-encoder")
    fi
  fi
  command -v node >/dev/null 2>&1 || MISSING+=("nodejs")
}

detect_install_cmd() {
  if command -v apt-get >/dev/null 2>&1; then
    echo "export DEBIAN_FRONTEND=noninteractive; apt-get update && apt-get install -y gstreamer1.0-tools gstreamer1.0-plugins-base gstreamer1.0-plugins-good gstreamer1.0-plugins-bad gstreamer1.0-pipewire nodejs && (apt-get install -y libgtk-3-0t64 || apt-get install -y libgtk-3-0)"
  elif command -v dnf >/dev/null 2>&1; then
    echo "dnf install -y gtk3 gstreamer1 gstreamer1-plugins-base gstreamer1-plugins-good gstreamer1-plugins-bad-free gstreamer1-plugin-openh264 pipewire-gstreamer nodejs"
  elif command -v pacman >/dev/null 2>&1; then
    echo "pacman -Sy --noconfirm --needed gtk3 gstreamer gst-plugins-base gst-plugins-good gst-plugins-bad gst-plugin-pipewire nodejs"
  elif command -v zypper >/dev/null 2>&1; then
    echo "zypper --non-interactive install gtk3 gstreamer gstreamer-plugins-base gstreamer-plugins-good gstreamer-plugins-bad pipewire-gstreamer nodejs"
  else
    echo ""
  fi
}

confirm_install() {
  local msg="$1"
  if command -v zenity >/dev/null 2>&1; then
    zenity --question --title="UntouchDesk Host — Setup Dependensi" --text="$msg" --ok-label="Install Otomatis" --cancel-label="Lewati" --width=440
  elif command -v kdialog >/dev/null 2>&1; then
    kdialog --title "UntouchDesk Host — Setup Dependensi" --yesno "$msg"
  else
    return 1
  fi
}

notify_error() {
  local msg="$1"
  if command -v zenity >/dev/null 2>&1; then
    zenity --error --title="UntouchDesk Host" --text="$msg" --width=440
  elif command -v kdialog >/dev/null 2>&1; then
    kdialog --title "UntouchDesk Host" --error "$msg"
  else
    echo "ERROR: $msg" >&2
  fi
}

check_missing_deps
if [ "${#MISSING[@]}" -gt 0 ]; then
  INSTALL_CMD="$(detect_install_cmd)"
  if [ -n "$INSTALL_CMD" ] && command -v pkexec >/dev/null 2>&1; then
    PROMPT_TEXT="UntouchDesk Host membutuhkan komponen sistem berikut agar bisa berjalan lancar:\n\n• ${MISSING[*]}\n\nKlik 'Install Otomatis' lalu masukkan password sistem Anda saat diminta."
    if confirm_install "$PROMPT_TEXT"; then
      if command -v zenity >/dev/null 2>&1; then
        pkexec sh -c "$INSTALL_CMD" 2>&1 | zenity --progress --pulsate --auto-close --no-cancel --title="UntouchDesk Host" --text="Menginstall dependensi sistem..." --width=380
        INSTALL_RC="${PIPESTATUS[0]}"
      else
        pkexec sh -c "$INSTALL_CMD"
        INSTALL_RC=$?
      fi
      if [ "$INSTALL_RC" -ne 0 ]; then
        notify_error "Instalasi dependensi belum selesai (kode: $INSTALL_RC).\nAnda tetap dapat mencoba membuka aplikasi atau menjalankan ulang AppImage."
      fi
    fi
  else
    notify_error "Dependensi berikut belum terpasang: ${MISSING[*]}.\nSilakan pasang melalui package manager distro Anda."
  fi
fi

cd "$HERE/opt/untouchdesk"
exec "$HERE/opt/untouchdesk/untouchdesk-host" "$@"
EOF
chmod 755 "$APPDIR/AppRun"

OUT_FILE="$DIST_DIR/UntouchDesk-Host-${VERSION}-x86_64.AppImage"
ARCH=x86_64 "$APPIMAGETOOL" --appimage-extract-and-run "$APPDIR" "$OUT_FILE"
chmod +x "$OUT_FILE"
ls -lh "$OUT_FILE"
