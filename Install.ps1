# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE.
#
# Installs (or uninstalls) the WTS module for the current user. Works from a local copy of the
# repository / release folder, or straight from GitHub:
#
#   irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install.ps1 | iex
#
# With options (pipe form cannot take parameters, so use a script block):
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install.ps1))) -Profile
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install.ps1))) -Ref v1.0.0
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install.ps1))) -Uninstall
#
# Parameters:
#   -Profile    also add a block to your PowerShell 7 profile that enables WTS in every Windows Terminal tab
#   -Ref <name> GitHub branch, tag or commit to download when no local copy is found (default: main)
#   -Uninstall  remove the module and the profile block
# (The Windows .exe installer is built from installer\Inno\WTS.iss, and a .NET version from installer\Dotnet.)
param(
    [switch]$Profile,
    [switch]$Uninstall,
    [string]$Ref = 'main'
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

$repo      = 'osdenprog/WTS'
$docs      = [Environment]::GetFolderPath('MyDocuments')
$dest      = Join-Path $docs 'PowerShell\Modules\WTS'
$profileFile = Join-Path $docs 'PowerShell\profile.ps1'
$markBegin = '# >>> WTS >>>'
$markEnd   = '# <<< WTS <<<'
$utf8      = New-Object System.Text.UTF8Encoding($false)

function Remove-ProfileBlock {
    if (-not (Test-Path -LiteralPath $profileFile)) { return }
    $text = [IO.File]::ReadAllText($profileFile)
    $pattern = '(?s)\r?\n?' + [regex]::Escape($markBegin) + '.*?' + [regex]::Escape($markEnd) + '\r?\n?'
    $new = [regex]::Replace($text, $pattern, "`r`n")
    if ($new -ne $text) {
        if ([string]::IsNullOrWhiteSpace($new)) { Remove-Item -LiteralPath $profileFile -Force }
        else { [IO.File]::WriteAllText($profileFile, $new.TrimEnd() + "`r`n", $utf8) }
    }
}

if ($Uninstall) {
    if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force }
    Remove-ProfileBlock
    Write-Host 'WTS removed. Close open terminal tabs to unload it.' -ForegroundColor Yellow
    return
}

# 1) Find the module source: next to this script, or download from GitHub.
$src = $null
$cleanup = $null
if ($PSScriptRoot) {
    $src = @('src\WTS', 'WTS') |
        ForEach-Object { Join-Path $PSScriptRoot $_ } |
        Where-Object { Test-Path -LiteralPath (Join-Path $_ 'WTS.psd1') } |
        Select-Object -First 1
}
if (-not $src) {
    Write-Host "Downloading WTS ($Ref) from GitHub..." -ForegroundColor Cyan
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('wts-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $cleanup = $tmp
    $zip = Join-Path $tmp 'src.zip'
    Invoke-WebRequest -Uri "https://github.com/$repo/archive/$Ref.zip" -OutFile $zip -UseBasicParsing
    Expand-Archive -LiteralPath $zip -DestinationPath $tmp -Force
    $psd1 = Get-ChildItem -LiteralPath $tmp -Recurse -Filter 'WTS.psd1' | Select-Object -First 1
    if (-not $psd1) { throw 'WTS.psd1 was not found in the downloaded archive.' }
    $src = $psd1.DirectoryName
}

# 2) Copy the module to the PowerShell modules folder.
try {
    if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
    Copy-Item -LiteralPath $src -Destination $dest -Recurse -Force
    Get-ChildItem -LiteralPath $dest -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
} finally {
    if ($cleanup -and (Test-Path -LiteralPath $cleanup)) { Remove-Item -LiteralPath $cleanup -Recurse -Force -ErrorAction SilentlyContinue }
}
Write-Host "Installed to $dest" -ForegroundColor Green

# 3) Optional: enable in every Windows Terminal PowerShell 7 tab.
if ($Profile) {
    Remove-ProfileBlock
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $profileFile) | Out-Null
    $block = "`r`n$markBegin`r`nif (`$env:WT_SESSION -and `$Host.Name -eq 'ConsoleHost') { Import-Module WTS -ErrorAction SilentlyContinue; if (Get-Command Enable-WTS -ErrorAction SilentlyContinue) { Enable-WTS } }`r`n$markEnd`r`n"
    $existing = if (Test-Path -LiteralPath $profileFile) { [IO.File]::ReadAllText($profileFile) } else { '' }
    [IO.File]::WriteAllText($profileFile, $existing + $block, $utf8)
    Write-Host "Profile updated: $profileFile" -ForegroundColor Green
}
Write-Host 'Open a NEW Windows Terminal tab, then run:  Import-Module WTS; Enable-WTS' -ForegroundColor Cyan
Write-Host 'Uninstall:  Install.ps1 -Uninstall   (see README)' -ForegroundColor DarkGray
