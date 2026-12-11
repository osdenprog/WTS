# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Snippet provider (on by default): your own shortcuts. Define them in settings.json:
#   "snippets": { "gs": "git status -sb", "dps": { "text": "docker ps -a", "description": "All containers" } }
# Typing the name (at the start of a command) offers the text; picking it replaces the name with the text.
# Turn it off with:  WTS-SetProviderEnabled -Name 'SnippetProvider' -Disable
#------------------------------------------------------------------------------

function Get-WTSSnippetCompletions {
    [CmdletBinding()] param([string]$Line, [int]$Cursor)
    $out = @()
    $sn = $script:WTS.Settings.snippets
    if (-not ($sn -is [hashtable]) -or $sn.Count -eq 0) { return $out }
    if ($null -eq $Line -or $Cursor -lt 1 -or $Cursor -gt $Line.Length) { return $out }
    $seg = $Line.Substring(0, $Cursor)
    $m = [regex]::Match($seg, '(?:^|[|;&({])\s*([^\s|;&({]+)$')
    if (-not $m.Success) { return $out }
    $word = $m.Groups[1].Value
    $start = $seg.Length - $word.Length
    foreach ($k in ($sn.Keys | Sort-Object)) {
        if (-not ([string]$k).StartsWith($word, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
        $v = $sn[$k]
        $text = ''; $desc = ''
        if ($v -is [hashtable]) { $text = [string]$v.text; $desc = [string]$v.description } else { $text = [string]$v }
        if (-not $text) { continue }
        $tip = "Snippet: $k`n"
        if ($desc) { $tip += "`n$desc`n" }
        $tip += "`n$text"
        $out += [pscustomobject]@{
            Display = [string]$k; InsertText = $text; ReplacementIndex = $start; ReplacementLength = $word.Length
            Tooltip = $tip; Kind = 'Snippet'; Score = 1.3; Provider = 'SnippetProvider'
        }
    }
    return $out
}

[void](WTS-RegisterProvider -Name 'SnippetProvider' -Enable -GetCompletions {
    param($line, $cursor)
    Get-WTSSnippetCompletions -Line $line -Cursor $cursor
})
