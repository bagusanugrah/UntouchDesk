#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-1.0.0}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DIST="$ROOT/dist"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

mkdir -p "$DIST"
mkdir -p "$STAGE/DEBIAN"
mkdir -p "$STAGE/usr/lib/applog-reader"
mkdir -p "$STAGE/usr/bin"
mkdir -p "$STAGE/usr/share/applications"
mkdir -p "$STAGE/usr/share/icons/hicolor/512x512/apps"

cp "$ROOT/tools/applog-reader/target/release/applog-decrypt" "$STAGE/usr/lib/applog-reader/applog-decrypt"
cp "$ROOT/tools/applog-reader/applog_viewer.py" "$STAGE/usr/lib/applog-reader/applog_viewer.py"
chmod 755 "$STAGE/usr/lib/applog-reader/applog-decrypt" "$STAGE/usr/lib/applog-reader/applog_viewer.py"

cat > "$STAGE/usr/bin/applog-reader" <<'EOF'
#!/usr/bin/env bash
exec /usr/bin/python3 /usr/lib/applog-reader/applog_viewer.py "$@"
EOF
chmod 755 "$STAGE/usr/bin/applog-reader"

cp "$ROOT/assets/untouchdesk-ud-512.png" "$STAGE/usr/share/icons/hicolor/512x512/apps/applog-reader.png"

cat > "$STAGE/usr/share/applications/applog-reader.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=AppLog Reader
Comment=Buka dan dekripsi file diagnostik .applog / .udlog (Developer)
Exec=/usr/bin/applog-reader %f
Icon=applog-reader
Terminal=false
Categories=Development;Utility;
MimeType=application/x-applog;application/x-udlog;
EOF

cat > "$STAGE/DEBIAN/control" <<EOF
Package: applog-reader
Version: ${VERSION}
Section: devel
Priority: optional
Architecture: amd64
Depends: python3, python3-gi, gir1.2-gtk-3.0
Maintainer: Bagus Anugrah <bagus-anugrah71@local>
Description: Universal developer decryptor and viewer for Anugrah Dev .applog and legacy .udlog diagnostic files.
EOF

OUT="$DIST/AppLog-Reader-${VERSION}-amd64.deb"
dpkg-deb --build --root-owner-group "$STAGE" "$OUT"
echo "Built: $OUT"
