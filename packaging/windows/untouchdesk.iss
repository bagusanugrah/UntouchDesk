; UntouchDesk Host — Windows Installer Script (Inno Setup)
; Builds UntouchDesk-Host-Setup-x64.exe cleanly on Windows CI or local Inno Setup.

#ifndef MyAppVersion
  #define MyAppVersion "1.0.8"
#endif

[Setup]
AppId={{8D6B2A1E-5D49-4F0B-9A2D-3E1F7C0B99A1}
AppName=UntouchDesk Host
AppVersion={#MyAppVersion}
AppPublisher=Anugrah[DEV]
AppPublisherURL=https://github.com/bagusanugrah/UntouchDesk
DefaultDirName={autopf}\UntouchDesk Host
DefaultGroupName=UntouchDesk Host
DisableProgramGroupPage=yes
OutputDir=..\..\dist
OutputBaseFilename=UntouchDesk-Host-{#MyAppVersion}-Setup-x64
SetupIconFile=..\..\host-desktop-flutter\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\host-desktop-flutter\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\host-rust\target\release\untouchdesk-engine.exe"; DestDir: "{app}\host-rust\target\release"; Flags: ignoreversion
Source: "..\..\signaling-server\server.mjs"; DestDir: "{app}\signaling-server"; Flags: ignoreversion
Source: "..\..\signaling-server\package.json"; DestDir: "{app}\signaling-server"; Flags: ignoreversion
Source: "..\..\signaling-server\node_modules\*"; DestDir: "{app}\signaling-server\node_modules"; Excludes: ".cache\*,.cache"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "install-deps.ps1"; DestDir: "{app}\installer"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\UntouchDesk Host"; Filename: "{app}\untouchdesk-host.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\UntouchDesk Host"; Filename: "{app}\untouchdesk-host.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\installer\install-deps.ps1"""; StatusMsg: "Checking and installing dependencies (Node.js, VC++ Runtime)..."; Flags: runhidden waituntilterminated
Filename: "{app}\untouchdesk-host.exe"; Description: "Launch UntouchDesk Host"; Flags: nowait postinstall skipifsilent
