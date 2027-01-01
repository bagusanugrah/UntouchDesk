# Automatically installs missing runtime dependencies for UntouchDesk Host on Windows.
# Runs elevated via Inno Setup (`PrivilegesRequired=admin`).

$ErrorActionPreference = "Continue"

function Has-Command($cmd) {
    return $null -ne (Get-Command $cmd -ErrorAction SilentlyContinue)
}

function Install-WingetPkg($id, $label) {
    Write-Host "[UntouchDesk] Installing $label ($id)..."
    winget install --id $id --exact --source winget --silent --accept-package-agreements --accept-source-agreements
}

if (-not (Has-Command "winget")) {
    Write-Warning "[UntouchDesk] winget tidak tersedia. Pastikan Node.js LTS, FFmpeg, dan VC++ Redistributable x64 terpasang."
    exit 0
}

# 1. Microsoft Visual C++ 2015-2022 Redistributable (x64)
$vcKey = "HKLM:\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64"
if (-not (Test-Path $vcKey)) {
    Install-WingetPkg "Microsoft.VCRedist.2015+.x64" "Visual C++ Redistributable (x64)"
} else {
    Write-Host "[UntouchDesk] VC++ Redistributable sudah terpasang."
}

# 2. Node.js LTS (for local LAN signaling server)
if (-not (Has-Command "node")) {
    Install-WingetPkg "OpenJS.NodeJS.LTS" "Node.js LTS"
} else {
    Write-Host "[UntouchDesk] Node.js sudah terpasang."
}

# Screen capture & H.264 encoding now run 100% in-process (DXGI + OpenH264) —
# external FFmpeg is no longer required on Windows!
