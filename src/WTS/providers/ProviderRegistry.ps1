# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Completion Provider Registry
# A provider is a scriptblock: param($line, $cursor) -> candidates with
#   Display, InsertText, ReplacementIndex, ReplacementLength, Tooltip, Kind,
#   Score, Provider
# -Mode auto|manual|off (or -Enable = auto): manual providers are asked only on request (their chord, or Ctrl+Space).
# Optional -Tag text (for example '(Python)'): shown in the popup footer while the provider's context is active.
# Optional -Context scriptblock (param($line,$cursor) -> $true/$false): the provider is asked only while its
# context is true (used by the language providers: Python code only inside python, C# only inside C# ...).
# -Exclusive: while its context is true, every provider that is not also active in this context is skipped.
# NOTE: never name a parameter $input or $matches (PowerShell automatic variables).
#------------------------------------------------------------------------------

$script:WTSProviders = [System.Collections.Generic.List[object]]::new()

# Provider modes:  auto = asked on every key press;  manual = only on request (its own chord, or Ctrl+Space);  off = never.
function ConvertTo-WTSProviderMode {
    param($Value)
    if ($Value -is [bool]) { if ($Value) { return 'auto' } else { return 'off' } }
    $t = ([string]$Value).Trim().ToLowerInvariant()
    if (@('auto', 'manual', 'off') -contains $t) { return $t }
    if (@('true', 'on', 'yes', '1') -contains $t) { return 'auto' }
    return 'off'
}

function Set-WTSProviderMode {
    param($Provider, [string]$Mode)
    $Provider.Mode = $Mode
    $Provider.Enabled = ($Mode -ne 'off')
}

function WTS-RegisterProvider {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][scriptblock]$GetCompletions,
        [scriptblock]$Context,
        [switch]$Exclusive,
        [string]$Tag = '',
        [ValidateSet('auto', 'manual', 'off')][string]$Mode,
        [switch]$Enable
    )
    $existing = $script:WTSProviders | Where-Object { $_.Name -eq $Name }
    if ($existing) { [void]$script:WTSProviders.Remove($existing) }
    $m = 'off'
    if ($Mode) { $m = $Mode } elseif ($Enable) { $m = 'auto' }
    $provider = [pscustomobject]@{
        Name           = $Name
        GetCompletions = $GetCompletions
        Enabled        = ($m -ne 'off')
        Mode           = $m
        Context        = $Context
        Exclusive      = $Exclusive.IsPresent
        Tag            = $Tag
        Order          = $script:WTSProviders.Count
    }
    $script:WTSProviders.Add($provider)
    return $provider
}

function WTS-UnregisterProvider {
    [CmdletBinding()] param([Parameter(Mandatory)][string]$Name)
    $existing = $script:WTSProviders | Where-Object { $_.Name -eq $Name }
    if ($existing) { [void]$script:WTSProviders.Remove($existing) }
}

function WTS-GetProvider {
    [CmdletBinding()] param([string]$Name)
    if ($Name) { return @($script:WTSProviders | Where-Object { $_.Name -eq $Name }) }
    return @($script:WTSProviders | Where-Object { $_.Enabled })
}

function Get-WTSActiveProvider {
    # The providers asked for this line: mode auto always; mode manual only when named in -Include (its chord)
    # or with -All (Ctrl+Space); mode off never. A provider with a -Context is asked only while its context is true;
    # while an exclusive provider's context is true, only the exclusive ones are asked.
    param([string]$Line, [int]$Cursor, [string[]]$Include = @(), [switch]$All)
    $res = New-Object System.Collections.Generic.List[object]
    $excl = $null
    $script:WTS.ActiveLang = ''
    foreach ($p in $script:WTSProviders) {
        $mode = $p.Mode
        if ($mode -eq 'off') { continue }
        if ($mode -eq 'manual' -and -not ($All -or ($Include -contains $p.Name))) { continue }
        if ($null -ne $p.Context) {
            $yes = $false
            try { $yes = [bool](& $p.Context $Line $Cursor) } catch { Write-WTSLog "context $($p.Name): $_" }
            if (-not $yes) { continue }
            if ($p.Exclusive) { if (-not $excl) { $excl = New-Object System.Collections.Generic.List[object] }; $excl.Add($p); continue }
        }
        $res.Add($p)
    }
    if ($excl) { $script:WTS.ActiveLang = [string]$excl[0].Tag; return $excl.ToArray() }
    return $res.ToArray()
}

function WTS-SetProviderEnabled {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name, [switch]$Enable, [switch]$Disable,
        [ValidateSet('auto', 'manual', 'off')][string]$Mode
    )
    $p = WTS-GetProvider -Name $Name | Select-Object -First 1
    if (-not $p) { Write-Warning "WTS: provider '$Name' not found."; return }
    if ($Mode) { Set-WTSProviderMode $p $Mode }
    elseif ($Disable) { Set-WTSProviderMode $p 'off' }
    else { Set-WTSProviderMode $p 'auto' }
}

#------------------------------------------------------------------------------
# Base provider: PowerShell completions via the engine's own CommandCompletion
# (the baseline of version 1.0.1). While you keep typing the same word, the previous full result is narrowed
# here (a prefix filter over the cached matches) instead of asking PowerShell again.
#------------------------------------------------------------------------------
$script:WTSPsCache = @{ Line = $null; Res = $null }

function New-WTSPsItem {
    param($Match, [int]$Index, [int]$Length)
    $tip = [string]$Match.ToolTip
    if ([string]::IsNullOrWhiteSpace($tip) -or $tip -eq $Match.ListItemText) { $tip = [string]$Match.CompletionText }
    [pscustomobject]@{
        Display           = [string]$Match.ListItemText
        InsertText        = [string]$Match.CompletionText
        ReplacementIndex  = $Index
        ReplacementLength = $Length
        Tooltip           = $tip
        Kind              = Get-WTSCompletionKind -ResultType $Match.ResultType
        Score             = 1.0
        Provider          = 'PowerShellCommandProvider'
    }
}

function Get-WTSPowerShellCompletions {
    [CmdletBinding()]
    param([string]$Line, [int]$Cursor, [int]$Max = 0)
    if ($Max -le 0) {
        $mi = 12
        try { $mi = [int]$script:WTS.Settings.maxItems } catch { }
        $Max = [Math]::Max(24, 2 * $mi)
        try { if ($script:WTS.Settings.learning -and $script:WTSUsage -and ($script:WTSUsage.cmd.Count + $script:WTSUsage.dir.Count) -gt 0) { $Max = [Math]::Max(60, 3 * $mi) } } catch { }
    }
    $out = New-Object System.Collections.Generic.List[object]
    try {
        $c = $script:WTSPsCache
        $useCache = $true
        try { $useCache = [bool]$script:WTS.Settings.performance.cache } catch { }

        # 1) narrow the previous result when only characters were appended to the same word
        if ($useCache -and $c.Res -and $null -ne $c.Line -and $Cursor -eq $Line.Length -and $Line.Length -gt $c.Line.Length -and
            $Line.StartsWith($c.Line, [System.StringComparison]::Ordinal)) {
            $idx = [int]$c.Res.ReplacementIndex
            $typed = $Line.Substring($idx)
            if ($typed -match '^-?[A-Za-z0-9_.-]+$') {
                $cmp = [System.StringComparison]::OrdinalIgnoreCase
                foreach ($m in $c.Res.CompletionMatches) {
                    if ($m.CompletionText.StartsWith($typed, $cmp) -or $m.ListItemText.StartsWith($typed, $cmp)) {
                        $out.Add((New-WTSPsItem $m $idx $typed.Length))
                        if ($out.Count -ge $Max) { break }
                    }
                }
                if ($out.Count -gt 0) {
                    $c.Line = $Line
                    Step-WTSCounter 'Narrowed'
                    return $out.ToArray()
                }
            }
        }

        # 2) ask PowerShell
        $res = [System.Management.Automation.CommandCompletion]::CompleteInput($Line, $Cursor, $null)
        $c.Line = $null; $c.Res = $null
        if (-not $res -or $res.CompletionMatches.Count -eq 0) { return @() }
        $n = [Math]::Min($Max, $res.CompletionMatches.Count)
        for ($i = 0; $i -lt $n; $i++) {
            $out.Add((New-WTSPsItem $res.CompletionMatches[$i] ([int]$res.ReplacementIndex) ([int]$res.ReplacementLength)))
        }
        # remember the result when it can be narrowed later: command names / parameter names at the end of the line
        if ($useCache -and $Cursor -eq $Line.Length -and ([int]$res.ReplacementIndex + [int]$res.ReplacementLength) -eq $Line.Length) {
            $typed0 = $Line.Substring([int]$res.ReplacementIndex)
            if ($typed0 -match '^-?[A-Za-z0-9_.-]*$') {
                $ok = $true
                foreach ($m in $res.CompletionMatches) {
                    $rt = [string]$m.ResultType
                    if ($rt -ne 'Command' -and $rt -ne 'ParameterName') { $ok = $false; break }
                }
                if ($ok) { $c.Line = $Line; $c.Res = $res }
            }
        }
    } catch { }
    return $out.ToArray()
}

function Get-WTSCompletionKind {
    param($ResultType)
    switch ([string]$ResultType) {
        'Command'            { 'Command' }
        'ParameterName'      { 'Parameter' }
        'ParameterValue'     { 'Value' }
        'Variable'           { 'Variable' }
        'ProviderItem'       { 'File' }
        'ProviderContainer'  { 'Folder' }
        'History'            { 'History' }
        'Method'             { 'Method' }
        'Property'           { 'Property' }
        'Type'               { 'Type' }
        'Namespace'          { 'Type' }
        'Keyword'            { 'Keyword' }
        default              { 'Text' }
    }
}

[void](WTS-RegisterProvider -Name 'PowerShellCommandProvider' -Enable -GetCompletions {
    param($line, $cursor)
    Get-WTSPowerShellCompletions -Line $line -Cursor $cursor
})
