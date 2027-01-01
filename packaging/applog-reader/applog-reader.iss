#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{C4E2A918-7F3B-4D60-9A5E-2B8D4C7F11A3}
AppName=AppLog Reader
AppVersion={#AppVersion}
AppPublisher=Anugrah Dev
DefaultDirName={autopf}\AppLog Reader
DefaultGroupName=AppLog Reader
OutputDir=..\..\dist
OutputBaseFilename=AppLog-Reader-{#AppVersion}-Windows-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Files]
Source: "..\..\tools\applog-reader\target\release\applog-decrypt.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\tools\applog-reader\applog_viewer.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\assets\untouchdesk-ud-512.png"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\AppLog Reader"; Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""{app}\applog_viewer.ps1"""
Name: "{autodesktop}\AppLog Reader"; Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""{app}\applog_viewer.ps1"""; Tasks: desktopicon

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"; Flags: unchecked
