# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Completion Provider Registry
# A provider is a scriptblock: param($line, $cursor) -> candidates with
#   Display, InsertText, ReplacementIndex, ReplacementLength, Tooltip, Kind,
#   Score, Provider
# NOTE: never name a parameter $input or $matches (PowerShell automatic variables).
#------------------------------------------------------------------------------

$script:WTSProviders = [System.Collections.Generic.List[object]]::new()

function Register-WTSProvider {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][scriptblock]$GetCompletions,
        [switch]$Enable
    )
    $existing = $script:WTSProviders | Where-Object { $_.Name -eq $Name }
    if ($existing) { [void]$script:WTSProviders.Remove($existing) }
    $provider = [pscustomobject]@{
        Name           = $Name
        GetCompletions = $GetCompletions
        Enabled        = $Enable.IsPresent
        Order          = $script:WTSProviders.Count
    }
    $script:WTSProviders.Add($provider)
    return $provider
}

function Unregister-WTSProvider {
    [CmdletBinding()] param([Parameter(Mandatory)][string]$Name)
    $existing = $script:WTSProviders | Where-Object { $_.Name -eq $Name }
    if ($existing) { [void]$script:WTSProviders.Remove($existing) }
}

function Get-WTSProvider {
    [CmdletBinding()] param([string]$Name)
    if ($Name) { return @($script:WTSProviders | Where-Object { $_.Name -eq $Name }) }
    return @($script:WTSProviders | Where-Object { $_.Enabled })
}

function Set-WTSProviderEnabled {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name, [switch]$Enable, [switch]$Disable)
    $p = Get-WTSProvider -Name $Name | Select-Object -First 1
    if (-not $p) { Write-Warning "WTS: provider '$Name' not found."; return }
    $p.Enabled = -not $Disable
}

#------------------------------------------------------------------------------
# Base provider: PowerShell completions via the engine's own CommandCompletion
#------------------------------------------------------------------------------
function Get-WTSPowerShellCompletions {
    [CmdletBinding()]
    param([string]$Line, [int]$Cursor, [int]$Max = 200)
    $out = [System.Collections.Generic.List[object]]::new()
    try {
        $res = [System.Management.Automation.CommandCompletion]::CompleteInput($Line, $Cursor, $null)
        if (-not $res -or $res.CompletionMatches.Count -eq 0) { return @() }
        $n = [Math]::Min($Max, $res.CompletionMatches.Count)
        for ($i = 0; $i -lt $n; $i++) {
            $c = $res.CompletionMatches[$i]
            $tip = [string]$c.ToolTip
            if ([string]::IsNullOrWhiteSpace($tip) -or $tip -eq $c.ListItemText) { $tip = [string]$c.CompletionText }
            $out.Add([pscustomobject]@{
                Display           = [string]$c.ListItemText
                InsertText        = [string]$c.CompletionText
                ReplacementIndex  = [int]$res.ReplacementIndex
                ReplacementLength = [int]$res.ReplacementLength
                Tooltip           = $tip
                Kind              = Get-WTSCompletionKind -ResultType $c.ResultType
                Score             = 1.0
                Provider          = 'PowerShellCommandProvider'
            })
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

[void](Register-WTSProvider -Name 'PowerShellCommandProvider' -Enable -GetCompletions {
    param($line, $cursor)
    Get-WTSPowerShellCompletions -Line $line -Cursor $cursor
})
