# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Learning: remembers which suggestions you pick and ranks them higher next time.
# Counts are kept per command ("git|checkout") and per folder ("C:\work|checkout"), in
# %APPDATA%\WTS\usage.json. Turn it off with the setting "learning": false.
#------------------------------------------------------------------------------

$script:WTSUsage = $null          # @{ cmd = @{ key = count }; dir = @{ key = count } }
$script:WTSUsagePicks = 0
$script:WTSUsageMaxKeys = 3000

function Get-WTSUsagePath { Join-Path (Join-Path $env:APPDATA 'WTS') 'usage.json' }

function Import-WTSUsage {
    if ($script:WTSUsage) { return }
    $u = @{ cmd = @{}; dir = @{} }
    try {
        $path = Get-WTSUsagePath
        if (Test-Path -LiteralPath $path) {
            $j = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            foreach ($grp in @('cmd', 'dir')) {
                if ($j.PSObject.Properties[$grp] -and $j.$grp) {
                    foreach ($p in $j.$grp.PSObject.Properties) { $u[$grp][$p.Name] = [int]$p.Value }
                }
            }
        }
    } catch { }
    $script:WTSUsage = $u
}

function Save-WTSUsage {
    if (-not $script:WTSUsage) { return }
    try {
        $path = Get-WTSUsagePath
        [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path))
        $script:WTSUsage | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $path -Encoding UTF8
    } catch { }
}

function Get-WTSUsageCommand {
    # The command word of the statement the cursor is in (lower case), or ''.
    param([string]$Line, [int]$Cursor)
    $seg = $Line.Substring(0, [Math]::Min([Math]::Max(0, $Cursor), $Line.Length))
    $all = [regex]::Matches($seg, '(?:^|[|;&({])\s*([^\s|;&(){}]+)')
    if ($all.Count -gt 0) { return $all[$all.Count - 1].Groups[1].Value.ToLowerInvariant() }
    return ''
}

function Get-WTSCwd {
    try { return (Get-Location).ProviderPath } catch { return '' }
}

function Get-WTSUsageBoost {
    # Added to the Score of an item: grows with how often this item was picked for this command / in this folder.
    param([string]$Cmd, [string]$Cwd, [string]$Text)
    if (-not $script:WTSUsage) { return 0.0 }
    $n = 0
    $k1 = ($Cmd + '|' + $Text).ToLowerInvariant()
    $k2 = ($Cwd + '|' + $Text).ToLowerInvariant()
    if ($script:WTSUsage.cmd.ContainsKey($k1)) { $n += $script:WTSUsage.cmd[$k1] }
    if ($script:WTSUsage.dir.ContainsKey($k2)) { $n += 2 * $script:WTSUsage.dir[$k2] }
    if ($n -le 0) { return 0.0 }
    return [Math]::Min(0.9, 0.25 * [Math]::Log(1 + $n))
}

function Add-WTSUsage {
    # Called when a suggestion is inserted.
    param($Item, [string]$Line, [int]$Cursor)
    if (-not $script:WTS.Settings.learning) { return }
    if (-not $Item -or [string]::IsNullOrEmpty([string]$Item.InsertText)) { return }
    Import-WTSUsage
    $cmd = Get-WTSUsageCommand $Line $Cursor
    $cwd = Get-WTSCwd
    $text = [string]$Item.InsertText
    $k1 = ($cmd + '|' + $text).ToLowerInvariant()
    $k2 = ($cwd + '|' + $text).ToLowerInvariant()
    $script:WTSUsage.cmd[$k1] = 1 + [int]$script:WTSUsage.cmd[$k1]
    $script:WTSUsage.dir[$k2] = 1 + [int]$script:WTSUsage.dir[$k2]
    $script:WTSUsagePicks++
    if ($script:WTSUsage.cmd.Count + $script:WTSUsage.dir.Count -gt $script:WTSUsageMaxKeys) {
        foreach ($grp in @('cmd', 'dir')) {
            $keep = @($script:WTSUsage[$grp].GetEnumerator() | Sort-Object Value -Descending | Select-Object -First ([int]($script:WTSUsageMaxKeys / 2 * 0.8)))
            $n = @{}
            foreach ($e in $keep) { $n[$e.Key] = $e.Value }
            $script:WTSUsage[$grp] = $n
        }
    }
    if ($script:WTSUsagePicks % 10 -eq 0) { Save-WTSUsage }
}

function WTS-ClearUsage {
    <#
    .SYNOPSIS
    Forgets what WTS learned about your choices (deletes %APPDATA%\WTS\usage.json).
    #>
    [CmdletBinding()] param()
    $script:WTSUsage = @{ cmd = @{}; dir = @{} }
    $script:WTSUsagePicks = 0
    try { $p = Get-WTSUsagePath; if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } } catch { }
    Write-Host 'WTS: learned usage cleared.' -ForegroundColor Cyan
}
