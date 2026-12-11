# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - History provider (switch: Ctrl+H): suggests earlier command lines (from the PSReadLine history
# file, read in the background) that start with what you typed. Picking one replaces the whole line.
# SWITCH: Ctrl+H (keyBindings.history) or the H button in the popup footer turns it on (asked on every key) or off
# for the current tab; Ctrl+Space always includes it. The press that switches it on also lists lines that merely
# contain the text (and the latest lines for an empty prompt). Default state: "HistoryProvider": "manual" under
# "providers" in settings.json ("auto" = on at start, "off" = never). Cheap: only the last 600 lines are scanned, max 4 hits.
#------------------------------------------------------------------------------

function Get-WTSHistoryLines {
    # The last 600 single-line history entries, newest first. Read by the background worker (job "history"),
    # re-read only when the history file changed; here we only look at the finished list.
    $h = $script:WTS.Shared.History
    if ($h) { return $h.Lines }
    return @()
}

function Get-WTSHistoryCompletions {
    [CmdletBinding()] param([string]$Line, [int]$Cursor)
    $out = @()
    if ($null -eq $Line -or $Cursor -ne $Line.Length) { return $out }
    $typed = $Line.TrimStart()
    if ($typed.IndexOf([char]10) -ge 0) { return $out }
    # asked by Ctrl+H: also lines that merely contain the text, and the latest lines for an empty prompt
    $asked = ($script:WTS.Requested -contains 'HistoryProvider')
    if ($typed.Length -lt 2 -and -not ($asked -and $typed.Length -eq 0)) { return $out }
    $lead = $Line.Length - $typed.Length
    $cmp = [System.StringComparison]::OrdinalIgnoreCase
    $lines = Get-WTSHistoryLines
    $c = 0
    $max = if ($asked) { 8 } else { 4 }
    $hit = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($h in $lines) {
        if ($typed.Length -eq 0 -or ($h.Length -gt $typed.Length -and $h.StartsWith($typed, $cmp))) {
            [void]$hit.Add($h)
            $out += [pscustomobject]@{
                Display = $h; InsertText = $h; ReplacementIndex = $lead; ReplacementLength = $typed.Length
                Tooltip = ("From your history`n`n" + $h); Kind = 'History'; Score = 0.95; Provider = 'HistoryProvider'
            }
            $c++
            if ($c -ge $max) { return $out }
        }
    }
    if ($asked -and $typed.Length -ge 2) {
        foreach ($h in $lines) {
            if (-not $hit.Contains($h) -and $h.IndexOf($typed, $cmp) -ge 0) {
                $out += [pscustomobject]@{
                    Display = $h; InsertText = $h; ReplacementIndex = $lead; ReplacementLength = $typed.Length
                    Tooltip = ("From your history (contains '" + $typed + "')`n`n" + $h); Kind = 'History'; Score = 0.9; Provider = 'HistoryProvider'
                }
                $c++
                if ($c -ge $max) { break }
            }
        }
    }
    return $out
}

[void](WTS-RegisterProvider -Name 'HistoryProvider' -Mode manual -GetCompletions {
    param($line, $cursor)
    Get-WTSHistoryCompletions -Line $line -Cursor $cursor
})
