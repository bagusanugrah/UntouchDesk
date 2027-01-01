#!/usr/bin/env bash
set -uo pipefail

# ==============================================================================
# UntouchDesk Host — Graphical Installer (Linux: Fedora / Ubuntu / Debian / Arch)
# Runs 100% in the background with native Zenity progress + pkexec password UI.
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
LOG_FILE="$SCRIPT_DIR/install.log"
APP_TITLE="UntouchDesk Host Installer"
APP_BIN="$ROOT_DIR/host-desktop-flutter/build/linux/x64/release/bundle/untouchdesk-host"
HOST_BIN="$ROOT_DIR/host-rust/target/release/untouchdesk-engine"

mkdir -p "$SCRIPT_DIR" "$HOME/.local/bin" "$HOME/.local/share/applications"
: > "$LOG_FILE"

# Extend PATH so GUI launches find Flutter, Cargo, NVM Node, and ~/.local/bin
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$HOME/development/flutter/bin:$HOME/flutter/bin:$PATH"
if [ -d "$HOME/.nvm/versions/node" ]; then
  LATEST_NVM="$(ls -1d "$HOME/.nvm/versions/node"/* 2>/dev/null | sort -V | tail -n1)"
  if [ -n "$LATEST_NVM" ]; then
    export PATH="$LATEST_NVM/bin:$PATH"
  fi
fi

# Helpers
has_cmd() { command -v "$1" >/dev/null 2>&1; }

show_error() {
  local msg="$1"
  if has_cmd zenity; then
    zenity --error --title="$APP_TITLE" --width=460 \
      --text="$msg\n\nLog detail tersimpan di:\n$LOG_FILE"
  else
    echo "ERROR: $msg (see $LOG_FILE)" >&2
  fi
  exit 1
}

# Detect Linux package manager & missing build deps
detect_missing_pkgs() {
  MISSING_PKGS=()
  if has_cmd dnf; then
    PKG_MGR="dnf"
    for p in clang ninja-build gtk3-devel cmake pkgconf-pkg-config gcc curl gstreamer1 gstreamer1-plugins-base gstreamer1-plugins-good gstreamer1-plugin-openh264 nodejs; do
      rpm -q "$p" >/dev/null 2>&1 || MISSING_PKGS+=("$p")
    done
  elif has_cmd apt-get; then
    PKG_MGR="apt"
    for p in clang ninja-build libgtk-3-dev cmake pkg-config gcc curl gstreamer1.0-tools gstreamer1.0-plugins-base gstreamer1.0-plugins-good gstreamer1.0-plugins-bad nodejs npm; do
      dpkg -s "$p" >/dev/null 2>&1 || MISSING_PKGS+=("$p")
    done
  elif has_cmd pacman; then
    PKG_MGR="pacman"
    for p in clang ninja gtk3 cmake pkgconf gcc curl gstreamer gst-plugins-base gst-plugins-good gst-plugins-bad nodejs npm; do
      pacman -Qi "$p" >/dev/null 2>&1 || MISSING_PKGS+=("$p")
    done
  else
    PKG_MGR="unknown"
  fi
}

detect_missing_pkgs
NEED_RUST=0; has_cmd cargo || NEED_RUST=1
NEED_TAILSCALE=0; has_cmd tailscale || NEED_TAILSCALE=1

SUMMARY="Installer akan menyiapkan <b>UntouchDesk Host</b> secara otomatis di belakang layar:\n"
if [ "${#MISSING_PKGS[@]}" -gt 0 ]; then
  SUMMARY+="\n• Paket sistem (minta password via popup):\n  <tt>${MISSING_PKGS[*]}</tt>"
else
  SUMMARY+="\n• Paket sistem: sudah lengkap ✓"
fi
if [ "$NEED_RUST" -eq 1 ]; then
  SUMMARY+="\n• Rust toolchain (rustup): akan dipasang"
else
  SUMMARY+="\n• Rust toolchain: sudah terpasang ✓"
fi
if [ "$NEED_TAILSCALE" -eq 1 ]; then
  SUMMARY+="\n• Tailscale (jalur internet permanen): akan dipasang"
else
  SUMMARY+="\n• Tailscale: sudah terpasang ✓"
fi
SUMMARY+="\n• Build aplikasi desktop &amp; mesin Rust"
SUMMARY+="\n• Tambahkan shortcut ke menu aplikasi Linux"

if ! has_cmd zenity; then
  show_error "Zenity tidak ditemukan. Silakan pasang zenity terlebih dahulu."
fi

zenity --question --title="$APP_TITLE" --width=500 \
  --ok-label="Pasang Sekarang" --cancel-label="Batal" \
  --text="$SUMMARY" || exit 0

if ! has_cmd flutter; then
  show_error "Flutter SDK belum ditemukan di PC ini.\nPastikan Flutter terpasang di ~/development/flutter atau ada di PATH."
fi

# Run installation steps while feeding percentage & status text to Zenity
run_install() {
  echo "5"; echo "# Memeriksa dependency sistem..."
  echo "=== UntouchDesk Installer started at $(date) ===" >> "$LOG_FILE"
  echo "ROOT_DIR=$ROOT_DIR PKG_MGR=$PKG_MGR MISSING=(${MISSING_PKGS[*]})" >> "$LOG_FILE"

  # 1. Install system packages with native GUI password prompt (pkexec)
  if [ "${#MISSING_PKGS[@]}" -gt 0 ]; then
    echo "15"; echo "# Meminta izin administrator untuk memasang paket sistem..."
    if ! has_cmd pkexec; then
      echo "ERROR_MSG=pkexec tidak ditemukan untuk popup password." >> "$LOG_FILE"
      return 1
    fi
    case "$PKG_MGR" in
      dnf)
        pkexec dnf install -y "${MISSING_PKGS[@]}" >> "$LOG_FILE" 2>&1 || return 1
        ;;
      apt)
        pkexec bash -c "apt-get update && apt-get install -y ${MISSING_PKGS[*]}" >> "$LOG_FILE" 2>&1 || return 1
        ;;
      pacman)
        pkexec pacman -Sy --noconfirm "${MISSING_PKGS[@]}" >> "$LOG_FILE" 2>&1 || return 1
        ;;
      *)
        echo "ERROR_MSG=Package manager Linux tidak dikenali." >> "$LOG_FILE"
        return 1
        ;;
    esac
  fi

  # 2. Install Rust toolchain if missing (user-space, no sudo)
  if [ "$NEED_RUST" -eq 1 ]; then
    echo "30"; echo "# Memasang Rust toolchain..."
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal >> "$LOG_FILE" 2>&1 || return 1
    export PATH="$HOME/.cargo/bin:$PATH"
  fi

  # 3. Install & configure Tailscale for permanent internet connectivity (UDP+TCP)
  if [ "$NEED_TAILSCALE" -eq 1 ]; then
    echo "42"; echo "# Memasang Tailscale untuk jalur internet permanen..."
    if ! has_cmd pkexec; then
      echo "ERROR_MSG=pkexec tidak ditemukan untuk popup password." >> "$LOG_FILE"
      return 1
    fi
    TARGET_USER="$(id -un)"
    pkexec bash -c "curl -fsSL https://tailscale.com/install.sh | sh && systemctl enable --now tailscaled && tailscale set --operator=$TARGET_USER" >> "$LOG_FILE" 2>&1 || return 1
  else
    echo "42"; echo "# Mengaktifkan layanan Tailscale..."
    if ! systemctl is-active --quiet tailscaled 2>/dev/null && has_cmd pkexec; then
      TARGET_USER="$(id -un)"
      pkexec bash -c "systemctl enable --now tailscaled && tailscale set --operator=$TARGET_USER" >> "$LOG_FILE" 2>&1 || true
    fi
  fi

  # 4. Install signaling server Node deps
  echo "52"; echo "# Menyiapkan signaling server lokal..."
  if [ ! -d "$ROOT_DIR/signaling-server/node_modules" ]; then
    (cd "$ROOT_DIR/signaling-server" && npm install --no-audit --no-fund) >> "$LOG_FILE" 2>&1 || return 1
  fi

  # 5. Build Rust host binary if not already compiled
  if [ ! -x "$HOST_BIN" ]; then
    echo "62"; echo "# Meng-compile mesin server Rust (bisa beberapa menit pertama kali)..."
    (cd "$ROOT_DIR/host-rust" && cargo build --release) >> "$LOG_FILE" 2>&1 || return 1
  fi

  # 6. Build Flutter Linux desktop release bundle
  echo "80"; echo "# Meng-compile aplikasi desktop GUI (Flutter Linux)..."
  (cd "$ROOT_DIR/host-desktop-flutter" && flutter pub get && flutter build linux --release) >> "$LOG_FILE" 2>&1 || return 1

  # 7. Register application shortcut in GNOME app menu
  echo "94"; echo "# Membuat shortcut aplikasi UntouchDesk Host..."
  DESKTOP_FILE="$HOME/.local/share/applications/untouchdesk-host.desktop"
  rm -f "$HOME/.local/share/applications/remote-pc-host.desktop"
  cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Name=UntouchDesk Host
Comment=Kendalikan PC dari HP Android (QR Pairing & WebRTC)
Exec=$APP_BIN
Path=$ROOT_DIR
Icon=$ROOT_DIR/assets/untouchdesk-ud-512.png
Terminal=false
Type=Application
Categories=Utility;Network;RemoteAccess;
EOF
  chmod +x "$DESKTOP_FILE"
  has_cmd update-desktop-database && update-desktop-database "$HOME/.local/share/applications" >> "$LOG_FILE" 2>&1 || true

  touch "$OK_MARKER"
  echo "100"; echo "# Selesai!"
  return 0
}

OK_MARKER="$SCRIPT_DIR/.install_ok"
rm -f "$OK_MARKER"

STATUS=0
set +e
run_install | zenity --progress \
  --title="$APP_TITLE" \
  --text="Memulai instalasi..." \
  --percentage=0 \
  --auto-close \
  --width=480 \
  --no-cancel
PIPE_RC=("${PIPESTATUS[@]}")
set -e
STATUS="${PIPE_RC[0]:-1}"

if [ "$STATUS" -ne 0 ] || [ ! -f "$OK_MARKER" ] || [ ! -x "$APP_BIN" ]; then
  rm -f "$OK_MARKER"
  if grep -qiE "dismiss|cancel|not authorized" "$LOG_FILE" 2>/dev/null; then
    show_error "Instalasi dibatalkan atau izin password ditolak."
  else
    show_error "Instalasi belum selesai atau ada error saat build.\nSilakan cek detail di file log."
  fi
fi
rm -f "$OK_MARKER"

# Optional desktop shortcut (only if user clicks Yes!)
DESKTOP_DIR="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"
if [ -d "$DESKTOP_DIR" ]; then
  if zenity --question --title="$APP_TITLE" --width=420 \
    --ok-label="Ya, Taruh di Desktop" --cancel-label="Cukup di Menu Aplikasi" \
    --text="<b>UntouchDesk Host</b> sudah terpasang! 🎉\n\nMau sekalian taruh ikon shortcut di Desktop juga?"
  then
    cp "$HOME/.local/share/applications/untouchdesk-host.desktop" "$DESKTOP_DIR/UntouchDesk-Host.desktop"
    chmod +x "$DESKTOP_DIR/UntouchDesk-Host.desktop"
    has_cmd gio && gio set "$DESKTOP_DIR/UntouchDesk-Host.desktop" metadata::trusted true 2>/dev/null || true
  fi
fi

has_cmd notify-send && notify-send "UntouchDesk Host" "Instalasi selesai! Siap dipakai tanpa terminal." || true

if zenity --question --title="$APP_TITLE" --width=420 \
  --ok-label="Buka Sekarang" --cancel-label="Nanti Saja" \
  --text="Instalasi berhasil! Mau langsung buka <b>UntouchDesk Host</b> sekarang?"
then
  nohup "$APP_BIN" >/dev/null 2>&1 &
fi
