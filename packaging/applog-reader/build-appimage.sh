#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-1.0.0}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DIST="$ROOT/dist"
APPDIR="$(mktemp -d)/AppLog-Reader.AppDir"
trap 'rm -rf "$(dirname "$APPDIR")"' EXIT

mkdir -p "$DIST" "$APPDIR/usr/bin"

cp "$ROOT/tools/applog-reader/target/release/applog-decrypt" "$APPDIR/usr/bin/applog-decrypt"
cp "$ROOT/tools/applog-reader/applog_viewer.py" "$APPDIR/usr/bin/applog_viewer.py"
chmod 755 "$APPDIR/usr/bin/applog-decrypt" "$APPDIR/usr/bin/applog_viewer.py"

cp "$ROOT/assets/untouchdesk-ud-512.png" "$APPDIR/applog-reader.png"

cat > "$APPDIR/applog-reader.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=AppLog Reader
Comment=Buka dan dekripsi file diagnostik .applog / .udlog (Developer)
Exec=AppRun %f
Icon=applog-reader
Terminal=false
Categories=Development;Utility;
MimeType=application/x-applog;application/x-udlog;
EOF

cat > "$APPDIR/AppRun" <<'EOF'
#!/usr/bin/env bash
HERE="$(dirname "$(readlink -f "$0")")"
exec /usr/bin/python3 "$HERE/usr/bin/applog_viewer.py" "$@"
EOF
chmod 755 "$APPDIR/AppRun"

TOOL="$ROOT/packaging/linux/appimagetool-x86_64.AppImage"
if [ ! -x "$TOOL" ]; then
  curl -fsSL -o "$TOOL" "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage"
  chmod +x "$TOOL"
fi

OUT="$DIST/AppLog-Reader-${VERSION}-x86_64.AppImage"
ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 "$TOOL" "$APPDIR" "$OUT"
echo "Built: $OUT"
