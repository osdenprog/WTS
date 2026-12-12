# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# Test-WTS.ps1 - static checks for the WTS repository. Used by the GitHub workflows (ci.yml, release.yml)
# and runnable by hand:   pwsh -File scripts\Test-WTS.ps1 [-Analyzer]
#
# Checks (exit code 1 when one fails):
#   1. every .ps1 / .psm1 / .psd1 parses without syntax errors
#   2. scripts are plain ASCII (Windows PowerShell 5.1 reads them without a BOM)
#   3. JSON files (settings.json) are valid JSON
#   4. module manifest: loads, exports match WTS.psm1, every exported command has a help entry in WTSprovider.ps1
#   5. WTSprovider.ps1 lists the same Install-WTS.ps1 options as the installer help
#   6. tool catalogs (providers\tools\*.txt) follow the catalog format
#   7. version is the same in WTS.psd1, Install-WTS.ps1, the NSIS script, build-installer.bat, release.yml and CHANGELOG.md
#   8. optional (-Analyzer): PSScriptAnalyzer, errors only
#------------------------------------------------------------------------------
[CmdletBinding()]
param([string]$Root, [switch]$Analyzer)

$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path -Parent $PSScriptRoot }
$Root = (Resolve-Path -LiteralPath $Root).Path
$script:fails = 0
$script:passes = 0

function Write-Result {
    param([bool]$Ok, [string]$Name, [string]$Detail = '')
    if ($Ok) { $script:passes++; Write-Host ("  [ OK ] {0}" -f $Name) -ForegroundColor Green }
    else {
        $script:fails++
        Write-Host ("  [FAIL] {0}" -f $Name) -ForegroundColor Red
        foreach ($l in @($Detail -split "`n" | Where-Object { $_ })) { Write-Host ("         {0}" -f $l) -ForegroundColor Red }
        if ($env:GITHUB_ACTIONS) { Write-Host ("::error title={0}::{1}" -f $Name, (($Detail -split "`n" | Select-Object -First 3) -join ' | ')) }
    }
}

function Get-Rel { param([string]$p) return $p.Substring($Root.Length).TrimStart('\', '/') }

$scripts = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Include '*.ps1', '*.psm1', '*.psd1' |
    Where-Object { $_.FullName -notmatch '[\\/](\.git|dist|release-files)[\\/]' })
Write-Host ("WTS checks in {0} ({1} script files)" -f $Root, $scripts.Count)

# 1. syntax
$bad = @()
foreach ($f in $scripts) {
    $tokens = $null; $errs = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errs)
    foreach ($e in @($errs)) { $bad += ("{0}:{1}: {2}" -f (Get-Rel $f.FullName), $e.Extent.StartLineNumber, $e.Message) }
}
Write-Result ($bad.Count -eq 0) 'PowerShell syntax (parser)' ($bad -join "`n")

# 2. ASCII only
$bad = @()
foreach ($f in $scripts) {
    $bytes = [IO.File]::ReadAllBytes($f.FullName)
    for ($i = 0; $i -lt $bytes.Length; $i++) {
        if ($bytes[$i] -gt 127) {
            $line = 1 + @($bytes[0..$i] | Where-Object { $_ -eq 10 }).Count
            $bad += ("{0}:{1}: non-ASCII byte" -f (Get-Rel $f.FullName), $line); break
        }
    }
}
Write-Result ($bad.Count -eq 0) 'Scripts are ASCII only' ($bad -join "`n")

# 2b. no generic List inside @( ) - PowerShell 7.7 throws "Argument types do not match" (use .ToArray() or foreach directly)
$bad = @()
foreach ($f in $scripts) {
    $txt = [IO.File]::ReadAllText($f.FullName)
    $names = @{}
    foreach ($mm in [regex]::Matches($txt, '\$([A-Za-z_][A-Za-z0-9_]*)\s*=\s*\(?New-Object\s+(?:System\.Collections\.Generic\.)?List\[')) { $names[$mm.Groups[1].Value.ToLowerInvariant()] = $true }
    foreach ($n in $names.Keys) {
        $rx = '@\(\s*\$' + [regex]::Escape($n) + '\s*\)'
        foreach ($mm in [regex]::Matches($txt, $rx, 'IgnoreCase')) {
            $line = 1 + ($txt.Substring(0, $mm.Index) -split "`n").Count - 1
            $bad += ("{0}:{1}: @(`${2}) wraps a generic List" -f (Get-Rel $f.FullName), $line, $n)
        }
    }
}
Write-Result ($bad.Count -eq 0) 'No generic List wrapped in @( ) (PowerShell 7.7)' ($bad -join "`n")

# 3. JSON
$bad = @()
foreach ($f in @(Get-ChildItem -LiteralPath $Root -Recurse -File -Filter '*.json' | Where-Object { $_.FullName -notmatch '[\\/](\.git|node_modules)[\\/]' })) {
    try { [void](Get-Content -LiteralPath $f.FullName -Raw | ConvertFrom-Json) } catch { $bad += ("{0}: {1}" -f (Get-Rel $f.FullName), $_.Exception.Message) }
}
Write-Result ($bad.Count -eq 0) 'JSON files are valid' ($bad -join "`n")

# 4. manifest, exports, help catalog
$modDir = Join-Path $Root 'src\WTS'
$psd1 = Join-Path $modDir 'WTS.psd1'
$psm1Text = [IO.File]::ReadAllText((Join-Path $modDir 'WTS.psm1'))
$man = $null
try { $man = Import-PowerShellDataFile -LiteralPath $psd1; Write-Result $true 'Module manifest can be read' } catch { Write-Result $false 'Module manifest can be read' $_.Exception.Message }
if ($man) {
    $m = [regex]::Match($psm1Text, '(?s)Export-ModuleMember\s+-Function\s+(.*?)-Alias\s+([^\r\n]+)')
    $psmFns = @(); $psmAl = @()
    if ($m.Success) {
        $psmFns = @($m.Groups[1].Value -split '[,\s`]+' | Where-Object { $_ -match '^[A-Za-z]' })
        $psmAl = @($m.Groups[2].Value -split '[,\s`]+' | Where-Object { $_ -match '^[A-Za-z]' })
    }
    $diff = @(Compare-Object ($psmFns | Sort-Object) ($man.FunctionsToExport | Sort-Object))
    Write-Result ($psmFns.Count -gt 0 -and $diff.Count -eq 0) 'WTS.psm1 and WTS.psd1 export the same commands' (($diff | ForEach-Object { "$($_.InputObject) only in " + $(if ($_.SideIndicator -eq '<=') { 'psm1' } else { 'psd1' }) }) -join "`n")
    $diff = @(Compare-Object ($psmAl | Sort-Object) ($man.AliasesToExport | Sort-Object))
    Write-Result ($diff.Count -eq 0) 'WTS.psm1 and WTS.psd1 export the same aliases' (($diff | ForEach-Object { "$($_.InputObject) differs" }) -join "`n")

    $helpText = [IO.File]::ReadAllText((Join-Path $modDir 'providers\WTSprovider.ps1'))
    $missing = @(@($man.FunctionsToExport) + @($man.AliasesToExport) | Where-Object { $helpText -notmatch ("@\('" + [regex]::Escape($_) + "'") -and $_ -ne 'WTS' })
    Write-Result ($missing.Count -eq 0) 'Every exported command has a help entry in WTSprovider.ps1' (($missing | ForEach-Object { "missing: $_" }) -join "`n")

    # dot-sourced files exist
    $bad = @()
    foreach ($mm in [regex]::Matches($psm1Text, "'((?:core|providers|ui)\\[A-Za-z]+\.ps1)'")) {
        if (-not (Test-Path -LiteralPath (Join-Path $modDir $mm.Groups[1].Value))) { $bad += "WTS.psm1 loads a missing file: $($mm.Groups[1].Value)" }
    }
    foreach ($ff in @(Get-ChildItem -LiteralPath $modDir -Recurse -File -Filter '*.ps1' | Where-Object { $_.Name -ne 'Diagnostic.ps1' -and $_.Name -ne 'SettingsWindow.ps1' -and $_.Name -ne 'AboutWindow.ps1' -and $_.Name -ne 'UiThread.ps1' })) {
        $rel = (Get-Rel $ff.FullName).Substring('src\WTS\'.Length) -replace '/', '\'
        if ($psm1Text.IndexOf($rel, [StringComparison]::OrdinalIgnoreCase) -lt 0) { $bad += "$rel is not loaded by WTS.psm1" }
    }
    Write-Result ($bad.Count -eq 0) 'WTS.psm1 loads every module file' ($bad -join "`n")
}

# 5. installer options vs popup help
$inst = [IO.File]::ReadAllText((Join-Path $Root 'Install-WTS.ps1'))
$helpText = [IO.File]::ReadAllText((Join-Path $modDir 'providers\WTSprovider.ps1'))
$hm = [regex]::Match($inst, '(?s)OPTIONS\r?\n(.*?)\r?\nEXAMPLES')
$instOpts = @(); $popupOpts = @()
if ($hm.Success) { $instOpts = @([regex]::Matches($hm.Groups[1].Value, '(?m)^\s{2}(?:-\w,\s)?(--[a-z-]+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique) }
$om = [regex]::Match($helpText, '(?s)function Get-WTSHelpOptions(.*?)function Format-WTSHelpTip')
if ($om.Success) { $popupOpts = @([regex]::Matches($om.Groups[1].Value, "@\('(--[a-z-]+)'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique) }
$diff = @(Compare-Object $instOpts $popupOpts)
Write-Result ($instOpts.Count -gt 0 -and $diff.Count -eq 0) 'Install-WTS.ps1 --help and the popup help list the same options' (($diff | ForEach-Object { "$($_.InputObject) only in " + $(if ($_.SideIndicator -eq '<=') { 'Install-WTS.ps1' } else { 'WTSprovider.ps1' }) }) -join "`n")

# 6. tool catalogs
$toolDir = Join-Path $modDir 'providers\tools'
$bad = @(); $nTools = 0
foreach ($f in @(Get-ChildItem -LiteralPath $toolDir -File -Filter '*.txt' | Where-Object { $_.Name -ine 'README.txt' })) {
    $tool = $null; $cmd = $null; $seenCmd = @{}; $n = 0
    foreach ($ln in [IO.File]::ReadAllLines($f.FullName)) {
        $n++
        $t = $ln.Trim()
        if ($t.Length -eq 0 -or $t.StartsWith('#')) { continue }
        foreach ($ch in $ln.ToCharArray()) { if ([int]$ch -gt 127) { $bad += "$($f.Name):${n}: non-ASCII character"; break } }
        if ($ln.Contains("`t")) { $bad += "$($f.Name):${n}: tab character" }
        $parts = @($t -split '\|' | ForEach-Object { $_.Trim() })
        if ($f.Name -ieq 'powershell.txt') {
            if ($parts.Count -ne 2 -or -not $parts[0] -or -not $parts[1]) { $bad += "$($f.Name):${n}: expected 'Name | description'" }
            continue
        }
        $head = @($parts[0] -split '\s+', 2)
        $kw = $head[0].ToLowerInvariant()
        $arg0 = ''; if ($head.Count -gt 1) { $arg0 = $head[1] }
        $ind = $ln.StartsWith(' ')
        if (-not $arg0) { $bad += "$($f.Name):${n}: missing name"; continue }
        switch ($kw) {
            'tool' { if ($parts.Count -lt 2 -or -not $parts[1]) { $bad += "$($f.Name):${n}: tool needs a description" }; $tool = $arg0; $cmd = $null; $seenCmd = @{}; $nTools++ }
            'cmd'  {
                if (-not $tool) { $bad += "$($f.Name):${n}: cmd before tool" }
                if ($parts.Count -lt 2 -or -not $parts[1]) { $bad += "$($f.Name):${n}: cmd needs a description" }
                if ($parts.Count -gt 3) { $bad += "$($f.Name):${n}: too many fields (a '|' inside the text?)" }
                if ($seenCmd.ContainsKey($arg0.ToLowerInvariant())) { $bad += "$($f.Name):${n}: duplicate cmd $arg0" }
                $seenCmd[$arg0.ToLowerInvariant()] = $true; $cmd = $arg0
            }
            'opt'  {
                if (-not $tool) { $bad += "$($f.Name):${n}: opt before tool" }
                if ($ind -and -not $cmd) { $bad += "$($f.Name):${n}: indented opt without a cmd" }
                if ($parts.Count -ne 2 -or -not $parts[1]) { $bad += "$($f.Name):${n}: opt needs 'opt names | description'" }
            }
            default { $bad += "$($f.Name):${n}: unknown keyword '$kw'" }
        }
    }
}
Write-Result ($bad.Count -eq 0) ("Tool catalogs follow the format ({0} tools)" -f $nTools) (($bad | Select-Object -First 30) -join "`n")


# 7. version everywhere
$ver = if ($man) { [string]$man.ModuleVersion } else { '' }
$bad = @()
$checks = @(
    @('Install-WTS.ps1', 'Install-WTS.ps1', "\`$ver\s*=\s*'([\d.]+)'"),
    @('installer\NSIS\WTS.nsi', 'WTS.nsi', '!define VERSION\s+"([\d.]+)"'),
    @('installer\NSIS\build-installer.bat', 'build-installer.bat', 'WTS-Setup-([\d.]+)\.exe'),
    @('.github\workflows\release.yml', 'release.yml', 'WTS-Setup-([\d.]+)\.exe'),
    @('CHANGELOG.md', 'CHANGELOG.md', '(?m)^## ([\d.]+)')
)
foreach ($c in $checks) {
    $p = Join-Path $Root $c[0]
    if (-not (Test-Path -LiteralPath $p)) { $bad += "$($c[1]): file not found"; continue }
    $mm = [regex]::Match([IO.File]::ReadAllText($p), $c[2])
    if (-not $mm.Success) { $bad += "$($c[1]): version not found" }
    elseif ($mm.Groups[1].Value -ne $ver) { $bad += "$($c[1]) says $($mm.Groups[1].Value), WTS.psd1 says $ver" }
}
Write-Result ($ver -and $bad.Count -eq 0) ("Version $ver is the same everywhere") ($bad -join "`n")

# 8. PSScriptAnalyzer (errors only)
if ($Analyzer) {
    try {
        if (-not (Get-Module -ListAvailable PSScriptAnalyzer)) { Install-Module PSScriptAnalyzer -Scope CurrentUser -Force -ErrorAction Stop }
        Import-Module PSScriptAnalyzer
        $res = @(Invoke-ScriptAnalyzer -Path $Root -Recurse -Severity Error -ExcludeRule PSUseApprovedVerbs)
        Write-Result ($res.Count -eq 0) 'PSScriptAnalyzer (errors)' (($res | ForEach-Object { "{0}:{1}: {2} ({3})" -f (Get-Rel $_.ScriptPath), $_.Line, $_.Message, $_.RuleName }) -join "`n")
    } catch { Write-Result $false 'PSScriptAnalyzer (errors)' $_.Exception.Message }
}

Write-Host ''
if ($script:fails -gt 0) { Write-Host ("{0} check(s) failed, {1} passed." -f $script:fails, $script:passes) -ForegroundColor Red; exit 1 }
Write-Host ("All {0} checks passed." -f $script:passes) -ForegroundColor Green
exit 0
