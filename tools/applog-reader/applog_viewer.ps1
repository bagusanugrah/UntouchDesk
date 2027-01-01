# Universal Anugrah Dev AppLog Reader — Native Windows Forms GUI
# Zero Python/GTK required; runs on Windows 10/11 built-in PowerShell + .NET WinForms.

param(
    [string]$InitialFile = ""
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$DecryptBin = Join-Path $ScriptDir "applog-decrypt.exe"
if (-not (Test-Path $DecryptBin)) {
    $DecryptBin = Join-Path $ScriptDir "target\release\applog-decrypt.exe"
}

$DefaultKeyCandidates = @(
    (Join-Path $env:USERPROFILE ".config\anugrahdev\applog_private.key"),
    (Join-Path $env:USERPROFILE ".config\untouchdesk-dev\udlog_private.key"),
    (Join-Path $ScriptDir "keys\applog_private.key")
)
$KeyPath = $DefaultKeyCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $KeyPath) { $KeyPath = $DefaultKeyCandidates[0] }

$script:FullText = ""
$script:CurrentFile = $null

$form = New-Object System.Windows.Forms.Form
$form.Text = "AppLog Reader"
$form.Size = New-Object System.Drawing.Size(960, 640)
$form.StartPosition = "CenterScreen"

$toolbar = New-Object System.Windows.Forms.FlowLayoutPanel
$toolbar.Dock = "Top"
$toolbar.Height = 44
$toolbar.Padding = New-Object System.Windows.Forms.Padding(8, 6, 8, 6)
$toolbar.AutoSize = $false

$btnOpen = New-Object System.Windows.Forms.Button
$btnOpen.Text = "Buka Log"
$btnOpen.AutoSize = $true

$btnKey = New-Object System.Windows.Forms.Button
$btnKey.Text = "Pilih Kunci"
$btnKey.AutoSize = $true

$btnCopy = New-Object System.Windows.Forms.Button
$btnCopy.Text = "Salin Semua"
$btnCopy.AutoSize = $true

$btnSave = New-Object System.Windows.Forms.Button
$btnSave.Text = "Simpan .txt"
$btnSave.AutoSize = $true

$filterLabel = New-Object System.Windows.Forms.Label
$filterLabel.Text = "Filter:"
$filterLabel.AutoSize = $true
$filterLabel.Padding = New-Object System.Windows.Forms.Padding(8, 6, 0, 0)

$searchBox = New-Object System.Windows.Forms.TextBox
$searchBox.Width = 240

$toolbar.Controls.AddRange(@($btnOpen, $btnKey, $btnCopy, $btnSave, $filterLabel, $searchBox))

$metaLabel = New-Object System.Windows.Forms.Label
$metaLabel.Dock = "Top"
$metaLabel.Height = 26
$metaLabel.Padding = New-Object System.Windows.Forms.Padding(12, 4, 12, 2)
$metaLabel.Text = "Pilih file .applog atau .udlog untuk mendekripsi."

$textBox = New-Object System.Windows.Forms.TextBox
$textBox.Dock = "Fill"
$textBox.Multiline = $true
$textBox.ReadOnly = $true
$textBox.ScrollBars = "Both"
$textBox.WordWrap = $false
$textBox.Font = New-Object System.Drawing.Font("Consolas", 10)

$form.Controls.Add($textBox)
$form.Controls.Add($metaLabel)
$form.Controls.Add($toolbar)

function Apply-Filter {
    $needle = $searchBox.Text.Trim().ToLowerInvariant()
    if ([string]::IsNullOrEmpty($needle)) {
        $textBox.Text = $script:FullText
        return
    }
    $lines = $script:FullText -split "`r?`n"
    $matched = $lines | Where-Object { $_.ToLowerInvariant().Contains($needle) }
    $textBox.Text = ($matched -join "`r`n")
}

function Load-AppLog([string]$filePath) {
    if (-not (Test-Path $DecryptBin)) {
        [System.Windows.Forms.MessageBox]::Show("Binary applog-decrypt.exe tidak ditemukan di:`n$DecryptBin", "Error", "OK", "Error") | Out-Null
        return
    }
    if (-not (Test-Path $KeyPath)) {
        [System.Windows.Forms.MessageBox]::Show("Kunci privat tidak ditemukan di:`n$KeyPath`n`nKlik 'Pilih Kunci' untuk memilih file applog_private.key kamu.", "Kunci Tidak Ditemukan", "OK", "Warning") | Out-Null
        return
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $DecryptBin
    $psi.Arguments = "decrypt `"$filePath`" `"$KeyPath`""
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8

    $proc = [System.Diagnostics.Process]::Start($psi)
    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()

    if ($proc.ExitCode -ne 0) {
        $msg = if ($stderr) { $stderr.Trim() } else { "Gagal mendekripsi file." }
        [System.Windows.Forms.MessageBox]::Show($msg, "Gagal Membuka Log", "OK", "Error") | Out-Null
        return
    }

    $script:CurrentFile = $filePath
    $script:FullText = $stdout -replace "`r?`n", "`r`n"
    $sizeKb = [Math]::Round(((Get-Item $filePath).Length / 1024.0), 1)
    $lineCount = ($stdout -split "`r?`n").Count
    $fileName = Split-Path -Leaf $filePath
    $metaLabel.Text = "$fileName  •  $lineCount baris  •  $sizeKb KB terenkripsi"
    Apply-Filter
}

$btnOpen.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = "Pilih File Log Terenkripsi (.applog / .udlog)"
    $dlg.Filter = "Encrypted App Log (*.applog;*.udlog)|*.applog;*.udlog|Semua File (*.*)|*.*"
    if ($dlg.ShowDialog() -eq "OK") {
        Load-AppLog $dlg.FileName
    }
})

$btnKey.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = "Pilih File Kunci Privat Developer"
    $dlg.Filter = "Key Files (*.key)|*.key|Semua File (*.*)|*.*"
    if ($dlg.ShowDialog() -eq "OK") {
        $script:KeyPath = $dlg.FileName
        if ($script:CurrentFile) {
            Load-AppLog $script:CurrentFile
        } else {
            $metaLabel.Text = "Kunci aktif: $script:KeyPath"
        }
    }
})

$btnCopy.Add_Click({
    if (-not [string]::IsNullOrEmpty($textBox.Text)) {
        [System.Windows.Forms.Clipboard]::SetText($textBox.Text)
    }
})

$btnSave.Add_Click({
    if ([string]::IsNullOrEmpty($script:FullText)) { return }
    $dlg = New-Object System.Windows.Forms.SaveFileDialog
    $dlg.Title = "Simpan Hasil Dekripsi (.txt)"
    $dlg.Filter = "Text Files (*.txt)|*.txt"
    $dlg.FileName = if ($script:CurrentFile) {
        [System.IO.Path]::GetFileNameWithoutExtension($script:CurrentFile) + ".txt"
    } else {
        "applog-decrypted.txt"
    }
    if ($dlg.ShowDialog() -eq "OK") {
        [System.IO.File]::WriteAllText($dlg.FileName, $script:FullText, [System.Text.Encoding]::UTF8)
    }
})

$searchBox.Add_TextChanged({ Apply-Filter })

if ($InitialFile -and (Test-Path $InitialFile)) {
    Load-AppLog $InitialFile
}

[void]$form.ShowDialog()
