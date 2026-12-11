# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Fuzzy provider (switch: Ctrl+F): at the start of a command, the letters you typed may be spread
# over the name:  gcm  finds  Get-Command,  gci  finds  Get-ChildItem,  dkr  finds  docker.
# Works on the in-memory list of command names that the background worker builds (no PowerShell completion
# call, no wildcard scan) and ranks the results: matches at the start of the name and after a "-" count more,
# consecutive letters count more. Prefix matches stay with the normal provider; fuzzy matches rank lower.
# SWITCH: Ctrl+F (keyBindings.fuzzy) or the F button in the popup footer turns it on (asked on every key) or off
# for the current tab; Ctrl+Space always includes it. Default state: "FuzzyProvider": "manual" under "providers"
# in settings.json ("auto" = on at start, "off" = never).   WTS-SetProviderEnabled -Name 'FuzzyProvider' -Disable
# Speed: at most 40 names per tier / 100 in total are scored, and the list for a word is cached for 15 seconds.
#------------------------------------------------------------------------------

$script:WTSFuzzyCache = @{ Word = ''; Stamp = [DateTime]::MinValue; Items = @() }

function Get-WTSFuzzyScore {
    # Quality 0..1 of a letters-in-order match of $Word in $Name, or -1 when it does not match.
    param([string]$Name, [string]$Word)
    $n = $Name.ToLowerInvariant(); $w = $Word.ToLowerInvariant()
    $j = 0; $q = 0.0; $prev = -2
    for ($i = 0; $i -lt $n.Length -and $j -lt $w.Length; $i++) {
        if ($n[$i] -eq $w[$j]) {
            if ($i -eq 0) { $q += 3 }
            elseif ($n[$i - 1] -eq '-') { $q += 2 }
            if ($i -eq $prev + 1) { $q += 2 }
            $q += 1
            $prev = $i; $j++
        }
    }
    if ($j -lt $w.Length) { return -1.0 }
    $max = 3.0 + 3.0 * $w.Length
    $s = [Math]::Min(1.0, $q / $max)
    return $s - 0.01 * [Math]::Max(0, $n.Length - $w.Length)
}

function Get-WTSFuzzyMatches {
    # Names (from the in-memory list of command names built by the background worker) that contain the letters of
    # $Word in order. The matching is done by the regex engine over one text block, so it costs about a millisecond.
    param([string]$Word)
    $text = $script:WTS.Shared.NameText
    $res = New-Object System.Collections.Generic.List[string]
    if (-not $text) { return $res }
    $esc = @($Word.ToCharArray() | ForEach-Object { [regex]::Escape([string]$_) })
    $any = '[^\n]*'
    $tiers = @(
        ('(?im)^' + $any + ($esc -join '') + $any + '$'),                       # the letters side by side
        ('(?im)^' + $esc[0] + $any + (($esc | Select-Object -Skip 1) -join $any) + $any + '$'),   # first letter starts the name
        ('(?im)^' + $any + ($esc -join $any) + $any + '$')                      # letters anywhere, in order
    )
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($pat in $tiers) {
        $cnt = 0
        $m = [regex]::Match($text, $pat)
        while ($m.Success -and $cnt -lt 40) {
            $v = $m.Value
            if ($v.Length -gt 0 -and $seen.Add($v)) { $res.Add($v); $cnt++ }
            $m = $m.NextMatch()
        }
        if ($res.Count -ge 100) { break }
    }
    return $res
}

function Get-WTSFuzzyCompletions {
    [CmdletBinding()] param([string]$Line, [int]$Cursor)
    $out = @()
    if ($null -eq $Line -or $Cursor -lt 2 -or $Cursor -gt $Line.Length) { return $out }
    $seg = $Line.Substring(0, $Cursor)
    $m = [regex]::Match($seg, '(?:^|[|;&({])\s*([A-Za-z][A-Za-z0-9-]*)$')
    if (-not $m.Success) { return $out }
    $word = $m.Groups[1].Value
    if ($word.Length -lt 2 -or $word.Length -gt 14) { return $out }
    $start = $seg.Length - $word.Length
    $c = $script:WTSFuzzyCache
    if ($c.Word -eq $word -and ([DateTime]::UtcNow - $c.Stamp).TotalSeconds -lt 15) {
        $items = $c.Items
    } else {
        $items = @()
        try {
            $names = New-Object System.Collections.Generic.List[string]
            $qs = New-Object System.Collections.Generic.List[double]
            $seq = 0
            foreach ($name in (Get-WTSFuzzyMatches $word)) {
                $q = Get-WTSFuzzyScore $name $word
                if ($q -lt 0) { continue }
                $names.Add($name); $qs.Add($q * 1000.0 - $seq * 0.001); $seq++
            }
            # native parallel-array sort (best first), top 8
            $na = $names.ToArray(); $ka = $qs.ToArray()
            [System.Array]::Sort($ka, $na); [System.Array]::Reverse($na); [System.Array]::Reverse($ka)
            $take = [Math]::Min(8, $na.Length)
            $list = New-Object System.Collections.Generic.List[object]
            for ($i = 0; $i -lt $take; $i++) { $list.Add([pscustomobject]@{ Name = $na[$i]; Text = $na[$i]; Tip = ''; Q = [Math]::Round($ka[$i] / 1000.0, 3) }) }
            $items = $list.ToArray()
        } catch { }
        $c.Word = $word; $c.Stamp = [DateTime]::UtcNow; $c.Items = $items
    }
    foreach ($it in $items) {
        $out += [pscustomobject]@{
            Display = $it.Name; InsertText = $it.Text; ReplacementIndex = $start; ReplacementLength = $word.Length
            Tooltip = $it.Text; Kind = 'Command'; Score = (0.4 + 0.5 * [Math]::Max(0.0, $it.Q)); Provider = 'FuzzyProvider'
        }
    }
    return $out
}

[void](WTS-RegisterProvider -Name 'FuzzyProvider' -Mode manual -GetCompletions {
    param($line, $cursor)
    Get-WTSFuzzyCompletions -Line $line -Cursor $cursor
})
