# ==============================================================================
# UntouchDesk Host — Graphical Installer (Windows)
# Installs missing dependencies via winget (UAC popup if needed), builds
# host-rust + host-desktop-flutter, creates Start Menu shortcut, and launches.
# ==============================================================================

Add-Type -AssemblyName System.Windows.Forms
$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir
$LogFile = Join-Path $ScriptDir "install-windows.log"
Start-Transcript -Path $LogFile -Force | Out-Null

function Show-Info($msg) {
  [System.Windows.Forms.MessageBox]::Show($msg, "UntouchDesk Host Installer", "OK", "Information") | Out-Null
}
function Show-Err($msg) {
  [System.Windows.Forms.MessageBox]::Show("$msg`n`nLog: $LogFile", "UntouchDesk Host Installer", "OK", "Error") | Out-Null
}

try {
  $confirm = [System.Windows.Forms.MessageBox]::Show(
    "Pasang UntouchDesk Host dan dependency yang belum tersedia secara otomatis?",
    "UntouchDesk Host Installer",
    "YesNo",
    "Question"
  )
  if ($confirm -ne "Yes") { exit 0 }

  if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    winget install --id OpenJS.NodeJS.LTS -e --accept-package-agreements --accept-source-agreements
  }
  if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
    winget install --id Rustlang.Rustup -e --accept-package-agreements --accept-source-agreements
  }
  if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
    winget install --id Gyan.FFmpeg -e --accept-package-agreements --accept-source-agreements
  }

  if (-not (Get-Command tailscale -ErrorAction SilentlyContinue)) {
    winget install --id Tailscale.Tailscale -e --accept-package-agreements --accept-source-agreements
  }

  Push-Location (Join-Path $RootDir "signaling-server")
  if (-not (Test-Path "node_modules")) { npm install --no-audit --no-fund }
  Pop-Location

  Push-Location (Join-Path $RootDir "host-rust")
  cargo build --release
  Pop-Location

  if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    Show-Err "Flutter SDK belum ditemukan. Pasang Flutter untuk Windows terlebih dahulu, lalu jalankan ulang installer ini."
    exit 1
  }

  Push-Location (Join-Path $RootDir "host-desktop-flutter")
  flutter pub get
  flutter build windows --release
  Pop-Location

  $ExePath = Join-Path $RootDir "host-desktop-flutter\build\windows\x64\runner\Release\untouchdesk-host.exe"
  $ShortcutPath = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\UntouchDesk Host.lnk"
  $WshShell = New-Object -ComObject WScript.Shell
  $Shortcut = $WshShell.CreateShortcut($ShortcutPath)
  $Shortcut.TargetPath = $ExePath
  $Shortcut.WorkingDirectory = $RootDir
  $Shortcut.Save()

  $launch = [System.Windows.Forms.MessageBox]::Show(
    "Instalasi selesai! Buka UntouchDesk Host sekarang?",
    "UntouchDesk Host Installer",
    "YesNo",
    "Information"
  )
  if ($launch -eq "Yes") {
    Start-Process $ExePath -WorkingDirectory $RootDir
  }
} catch {
  Show-Err "Terjadi error: $($_.Exception.Message)"
  exit 1
} finally {
  Stop-Transcript | Out-Null
}
