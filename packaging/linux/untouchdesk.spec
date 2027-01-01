Name:           untouchdesk-host
Version:        %{?pkg_version}%{!?pkg_version:1.0.8}
Release:        1%{?dist}
Summary:        Control your PC from Android with zero touch (Rust + WebRTC)

License:        Proprietary
URL:            https://github.com/bagusanugrah/UntouchDesk

# Exclude private bundled Flutter libs from RPM provides/requires scanning
%global __provides_exclude_from ^/opt/untouchdesk/.*$
%global __requires_exclude ^(libflutter_linux_gtk|libapp)\.so.*$
%global _build_id_links none

Requires:       gtk3
Requires:       gstreamer1
Requires:       gstreamer1-plugins-base
Requires:       gstreamer1-plugins-good
Requires:       gstreamer1-plugins-bad-free
Requires:       pipewire-gstreamer
Requires:       nodejs
Recommends:     xdotool
Recommends:     gstreamer1-plugin-openh264
Recommends:     wl-clipboard
Recommends:     xdg-desktop-portal

%description
UntouchDesk Host turns your Linux PC into a low-latency WebRTC remote desktop
host controlled from your Android phone via one-time QR pairing, end-to-end
encrypted signaling, and automatic LAN + Internet failover.

%install
mkdir -p %{buildroot}/opt/untouchdesk
mkdir -p %{buildroot}/usr/bin
mkdir -p %{buildroot}/usr/share/applications
mkdir -p %{buildroot}/usr/share/icons/hicolor/512x512/apps

cp -a %{_sourcedir}/bundle/. %{buildroot}/opt/untouchdesk/
mkdir -p %{buildroot}/opt/untouchdesk/host-rust/target/release
cp -a %{_sourcedir}/untouchdesk-engine %{buildroot}/opt/untouchdesk/host-rust/target/release/untouchdesk-engine
mkdir -p %{buildroot}/opt/untouchdesk/signaling-server
cp -a %{_sourcedir}/signaling-server/. %{buildroot}/opt/untouchdesk/signaling-server/
rm -rf %{buildroot}/opt/untouchdesk/signaling-server/node_modules/.cache %{buildroot}/opt/untouchdesk/signaling-server/.wrangler %{buildroot}/opt/untouchdesk/signaling-server/worker.js %{buildroot}/opt/untouchdesk/signaling-server/wrangler.toml
mkdir -p %{buildroot}/opt/untouchdesk/assets
cp -a %{_sourcedir}/untouchdesk-ud-512.png %{buildroot}/opt/untouchdesk/assets/untouchdesk-ud-512.png
cp -a %{_sourcedir}/untouchdesk-ud-512.png %{buildroot}/usr/share/icons/hicolor/512x512/apps/untouchdesk-ud.png

cat > %{buildroot}/usr/bin/untouchdesk-host <<'EOF'
#!/usr/bin/env bash
cd /opt/untouchdesk
exec /opt/untouchdesk/untouchdesk-host "$@"
EOF
chmod 755 %{buildroot}/usr/bin/untouchdesk-host

cat > %{buildroot}/usr/share/applications/untouchdesk-host.desktop <<'EOF'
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

%files
/opt/untouchdesk
/usr/bin/untouchdesk-host
/usr/share/applications/untouchdesk-host.desktop
/usr/share/icons/hicolor/512x512/apps/untouchdesk-ud.png
