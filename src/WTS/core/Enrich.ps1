# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Enrichment of the final suggestions (only the few items that are shown). Dictionary lookups only: nothing
# here may call Get-Command or parse the line (that is what made 1.0.2 slow); what needs them comes from the
# background worker's tables and shows up from the next key press.
#   - aliases: "ls -> Get-ChildItem" with the description of the native command
#   - cmdlets / functions: description and their aliases
#   - parameters: type, mandatory, position, pipeline, allowed values, aliases
#   - the letters you typed (for highlighting in the list)
#------------------------------------------------------------------------------

$script:WTSAliasMap = $null       # target command (lower case) -> alias names
$script:WTSAliasDef = $null       # alias name (lower case) -> the command it stands for
$script:WTSSnapStamp = [DateTime]::MinValue

function Update-WTSSnapshot {
    # Aliases and function names of THIS session (cheap, in-memory). Done at Enable, on Enter every 30 s and by
    # WTS-Refresh - never while a key is handled. Returns the names for the worker's command-name list.
    $def = @{}; $map = @{}
    $names = New-Object System.Collections.Generic.List[string]
    try {
        foreach ($a in @(Get-Alias -ErrorAction SilentlyContinue)) {
            $t = [string]$a.Definition
            if (-not $t) { continue }
            $def[([string]$a.Name).ToLowerInvariant()] = $t
            $k = $t.ToLowerInvariant()
            if (-not $map.ContainsKey($k)) { $map[$k] = New-Object System.Collections.Generic.List[string] }
            $map[$k].Add([string]$a.Name)
            $names.Add([string]$a.Name)
        }
    } catch { }
    try { foreach ($f in @(Get-ChildItem -Path Function: -ErrorAction SilentlyContinue)) { $names.Add([string]$f.Name) } } catch { }
    $script:WTSAliasDef = $def
    $script:WTSAliasMap = $map
    $script:WTSSnapStamp = [DateTime]::UtcNow
    return @{ Names = $names.ToArray() }
}

function Get-WTSAliasMap {
    if (-not $script:WTSAliasMap) { [void](Update-WTSSnapshot) }
    return $script:WTSAliasMap
}

function Get-WTSMatchIndexes {
    # Positions in $Text that correspond to the typed letters (prefix, or letters in order for fuzzy matches).
    param([string]$Text, [string]$Typed)
    $res = @()
    if ([string]::IsNullOrEmpty($Typed) -or [string]::IsNullOrEmpty($Text)) { return $res }
    $leaf = $Typed
    $i = $Typed.LastIndexOfAny([char[]]@('\', '/'))
    if ($i -ge 0) { $leaf = $Typed.Substring($i + 1) }
    if ($leaf.Length -eq 0) { return $res }
    $cmp = [System.StringComparison]::OrdinalIgnoreCase
    if ($Text.StartsWith($leaf, $cmp)) { return @(0..($leaf.Length - 1)) }
    $idx = New-Object System.Collections.Generic.List[int]
    $j = 0
    for ($k = 0; $k -lt $Text.Length -and $j -lt $leaf.Length; $k++) {
        if ([char]::ToLowerInvariant($Text[$k]) -eq [char]::ToLowerInvariant($leaf[$j])) { $idx.Add($k); $j++ }
    }
    if ($j -lt $leaf.Length) { return @() }
    return $idx.ToArray()
}

function Get-WTSParameterTip {
    # Details of a parameter of the command in the line, from the table the worker built for that command
    # (job "paramtips"). The first time the table is not there yet: the normal PowerShell tooltip is shown and
    # the table is requested; it is used from the next key press on.
    param([string]$Cmd, [string]$ParamName)
    $sh = $script:WTS.Shared
    if (-not $sh -or -not $Cmd) { return '' }
    $cmd = $Cmd
    $tbl = $sh.ParamTips[$cmd]
    if ($null -eq $tbl) {
        [void](Send-WTSJob 'paramtips' $cmd @{ Name = $cmd } 600)
        return ''
    }
    $v = $tbl[$ParamName.TrimStart('-').ToLowerInvariant()]
    if ($v) { return [string]$v }
    return ''
}

function Update-WTSItemInfo {
    # Final touches on the items that will be shown. Never throws.
    param([object[]]$Items, [string]$Line, [int]$Cursor)
    $hl = [bool]$script:WTS.Settings.highlightMatch
    $pcmd = $null
    foreach ($x in $Items) {
        try {
            $typed = ''
            if ($x.ReplacementIndex -ge 0 -and ($x.ReplacementIndex + $x.ReplacementLength) -le $Line.Length) { $typed = $Line.Substring($x.ReplacementIndex, $x.ReplacementLength) }
            $isPs = ($x.Provider -eq 'PowerShellCommandProvider' -or $x.Provider -eq 'FuzzyProvider')

            if ($isPs -and $x.Kind -eq 'Command') {
                $name = [string]$x.InsertText
                if ($name -match '^[\w.-]+$') {
                    $orig = [string]$x.Tooltip
                    $lines = New-Object System.Collections.Generic.List[string]
                    $adef = $script:WTSAliasDef
                    $tname = $null
                    if ($adef) {
                        $tname = $adef[$name.ToLowerInvariant()]
                        $guard = 0
                        while ($tname -and $adef.ContainsKey($tname.ToLowerInvariant()) -and $guard -lt 4) { $tname = $adef[$tname.ToLowerInvariant()]; $guard++ }
                    }
                    if ($tname) {
                        $x.Kind = 'Alias'
                        $x.Display = $name + '  ' + [char]0x2192 + '  ' + $tname
                        $lines.Add("$name is an alias of $tname")
                        $d = Get-WTSCmdletDescription $tname
                        if ($d) { $lines.Add(''); $lines.Add($d) }
                        $others = @()
                        $am = Get-WTSAliasMap
                        if ($am.ContainsKey($tname.ToLowerInvariant())) { $others = @($am[$tname.ToLowerInvariant()] | Where-Object { $_ -ne $name }) }
                        if ($others.Count -gt 0) { $lines.Add(''); $lines.Add('Other aliases: ' + ($others -join ', ')) }
                        $syn = $script:WTS.Shared.Syntax[$tname.ToLowerInvariant()]
                        if ($null -eq $syn) { [void](Send-WTSJob 'syntax' $tname @{ Name = $tname } 600) }
                        elseif ($syn) { $lines.Add(''); $lines.Add('SYNTAX'); $lines.Add($syn) }
                        $x.Tooltip = ($lines.ToArray() -join "`n")
                    } else {
                        $d = Get-WTSCmdletDescription $name
                        $am = Get-WTSAliasMap
                        $al = $am[$name.ToLowerInvariant()]
                        if ($d) {
                            $lines.Add($name); $lines.Add(''); $lines.Add($d)
                            if ($al) { $lines.Add(''); $lines.Add('Aliases: ' + ($al -join ', ')) }
                            if ($orig -and $orig -ne $name) { $lines.Add(''); $lines.Add('SYNTAX'); $lines.Add($orig) }
                            $x.Tooltip = ($lines.ToArray() -join "`n")
                        } elseif ($al) {
                            $x.Tooltip = $orig + "`n`nAliases: " + ($al -join ', ')
                        }
                    }
                }
            } elseif ($isPs -and $x.Kind -eq 'Parameter') {
                if ($null -eq $pcmd) { $pcmd = Get-WTSUsageCommand $Line $Cursor }
                $tip = Get-WTSParameterTip $pcmd ([string]$x.InsertText)
                if ($tip) { $x.Tooltip = $tip }
            }

            if ($hl -and $typed) {
                $disp = [string]$x.Display
                $mi = Get-WTSMatchIndexes $disp $typed
                if ($mi.Count -gt 0) { Add-Member -InputObject $x -NotePropertyName Match -NotePropertyValue ([int[]]$mi) -Force }
            }
        } catch { Write-WTSLog "enrich: $_" }
    }
}

function WTS-Alias {
    <#
    .SYNOPSIS
    Lists the aliases loaded in this session with the command each one stands for and its description.
    #>
    [CmdletBinding()] param([string]$Name = '*')
    foreach ($a in @(Get-Alias -Name $Name -ErrorAction SilentlyContinue | Sort-Object Name)) {
        $t = [string]$a.Definition
        [pscustomobject]@{ Alias = $a.Name; Command = $t; Description = (Get-WTSCmdletDescription $t) }
    }
}
