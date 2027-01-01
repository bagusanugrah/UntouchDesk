%define _build_id_links none

Name:           applog-reader
Version:        %{?pkg_version}%{!?pkg_version:1.0.0}
Release:        1%{?dist}
Summary:        Universal developer decryptor and viewer for Anugrah Dev .applog and legacy .udlog files
License:        Proprietary
BuildArch:      x86_64
Requires:       python3, python3-gobject, gtk3

%description
Developer-only desktop GUI tool for decrypting and inspecting encrypted .applog
and legacy .udlog diagnostic logs from Anugrah Dev apps.

%install
mkdir -p %{buildroot}/usr/lib/applog-reader
mkdir -p %{buildroot}/usr/bin
mkdir -p %{buildroot}/usr/share/applications
mkdir -p %{buildroot}/usr/share/icons/hicolor/512x512/apps

install -m 755 %{_sourcedir}/applog-decrypt %{buildroot}/usr/lib/applog-reader/applog-decrypt
install -m 755 %{_sourcedir}/applog_viewer.py %{buildroot}/usr/lib/applog-reader/applog_viewer.py
install -m 644 %{_sourcedir}/untouchdesk-ud-512.png %{buildroot}/usr/share/icons/hicolor/512x512/apps/applog-reader.png

cat > %{buildroot}/usr/bin/applog-reader <<'EOF'
#!/usr/bin/env bash
exec /usr/bin/python3 /usr/lib/applog-reader/applog_viewer.py "$@"
EOF
chmod 755 %{buildroot}/usr/bin/applog-reader

cat > %{buildroot}/usr/share/applications/applog-reader.desktop <<'EOF'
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

%files
/usr/lib/applog-reader/applog-decrypt
/usr/lib/applog-reader/applog_viewer.py
/usr/bin/applog-reader
/usr/share/applications/applog-reader.desktop
/usr/share/icons/hicolor/512x512/apps/applog-reader.png
