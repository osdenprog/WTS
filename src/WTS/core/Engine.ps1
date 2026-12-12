# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Engine
# Everything runs synchronously INSIDE PSReadLine key handlers:
#   - buffer is read with the public GetBufferState API
#   - completions come from CommandCompletion.CompleteInput (via the providers)
#   - the popup is a separate WPF thread (ui\UiThread.ps1) driven through
#     ui\OverlayWindow.ps1
# No timers / event subscriptions: those never ran reliably while PSReadLine
# blocks the shell thread.
#------------------------------------------------------------------------------

$script:WTS = @{
    Enabled = $false; Settings = $null; SettingsStamp = $null; SettingsPath = $null
    LastSettingsCheck = [DateTime]::MinValue
    Ui = $null; Visible = $false
    Items = @(); Index = 0
    Chords = @(); Paused = $false
    FolderRules = @(); BaseSettings = $null; FolderCwd = $null
    Shared = $null         # results published by the background worker (core\Worker.ps1); key handlers only read it
    Worker = $null; Cwd = ''; ActiveLang = ''; Requested = @(); Stale = $false; HistoryPath = $null
    LastEnter = [DateTime]::MinValue; OrigChords = @{}; LastLog = $null; SkipRun = 0
    Pasting = $false; LastKeyTick = [long]0
}

function Sync-WTSSettings {
    # Reload settings when the file changed (checked at most every 3 s).
    $now = [DateTime]::UtcNow
    if (($now - $script:WTS.LastSettingsCheck).TotalMilliseconds -lt 3000) { return }
    $script:WTS.LastSettingsCheck = $now
    try {
        $reload = $false
        if ($script:WTS.WtPath -and (Test-Path -LiteralPath $script:WTS.WtPath)) {
            if ((Get-Item -LiteralPath $script:WTS.WtPath).LastWriteTimeUtc -ne $script:WTS.WtStamp) { $reload = $true }
        }
        $path = Get-WTSSettingsPath
        if ($reload) { [void](WTS-ImportSettings); Stop-WTSUi }
        elseif ($path) {
            $stamp = (Get-Item -LiteralPath $path).LastWriteTimeUtc
            if ($stamp -ne $script:WTS.SettingsStamp -or $path -ne $script:WTS.SettingsPath) {
                [void](WTS-ImportSettings)
                Stop-WTSUi      # restarted lazily with the new theme on next show
            }
        }
    } catch { Write-WTSLog "Sync-WTSSettings: $_" }
}

function Get-WTSCandidates {
    # Asks the providers for this line and returns the best items. Everything here is in-memory work:
    # sorting is a native parallel-array sort (no Sort-Object / Add-Member per item), de-duplication a HashSet.
    [CmdletBinding()] param([string]$Line, [int]$Cursor, [string[]]$Include = @(), [switch]$All)
    Initialize-WTSShared
    $script:WTS.Requested = $Include
    $items = New-Object System.Collections.Generic.List[object]
    $keys = New-Object System.Collections.Generic.List[double]
    $seq = 0
    foreach ($p in (Get-WTSActiveProvider -Line $Line -Cursor $Cursor -Include $Include -All:$All)) {
        $t0 = Get-WTSTick
        try {
            foreach ($x in @(& $p.GetCompletions $Line $Cursor)) {
                if ($null -eq $x) { continue }
                $items.Add($x)
                $keys.Add(([double]$x.Score) * 1000000.0 - $seq)      # unique key: score first, then provider order
                $seq++
            }
        } catch { Write-WTSLog "provider $($p.Name): $_" }
        $ms = Get-WTSElapsedMs $t0
        Add-WTSPerf $p.Name $ms
        Test-WTSSlowProvider $p $ms
    }
    $u = $script:WTSUsage
    if ($script:WTS.Settings.learning -and $u -and ($u.cmd.Count + $u.dir.Count) -gt 0 -and $items.Count -gt 0) {
        # Learned usage: items you pick often (for this command / in this folder) rank higher.
        try {
            $ucmd = Get-WTSUsageCommand $Line $Cursor
            $ucwd = [string]$script:WTS.Cwd
            for ($i = 0; $i -lt $items.Count; $i++) {
                $txt = [string]$items[$i].InsertText
                $n = 0
                $k1 = ($ucmd + '|' + $txt).ToLowerInvariant()
                if ($u.cmd.ContainsKey($k1)) { $n += $u.cmd[$k1] }
                $k2 = ($ucwd + '|' + $txt).ToLowerInvariant()
                if ($u.dir.ContainsKey($k2)) { $n += 2 * $u.dir[$k2] }
                if ($n -gt 0) {
                    $b = [Math]::Min(0.9, 0.25 * [Math]::Log(1 + $n))
                    $keys[$i] += $b * 1000000.0
                    $items[$i].Score = [double]$items[$i].Score + $b
                }
            }
        } catch { Write-WTSLog "usage boost: $_" }
    }
    $arr = $items.ToArray(); $ka = $keys.ToArray()
    [System.Array]::Sort($ka, $arr)
    [System.Array]::Reverse($arr)
    $max = [int]$script:WTS.Settings.maxItems
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $final = New-Object System.Collections.Generic.List[object]
    foreach ($x in $arr) {
        if ($seen.Add([string]$x.InsertText)) { $final.Add($x); if ($final.Count -ge $max) { break } }
    }
    $t1 = Get-WTSTick
    $result = $final.ToArray()          # a plain array: passing the List itself to @() failed in PowerShell 7.7 ("Argument types do not match")
    Update-WTSItemInfo -Items $result -Line $Line -Cursor $Cursor
    Add-WTSPerf 'enrich' (Get-WTSElapsedMs $t1)
    return $result
}

function Get-WTSWordLength {
    param([string]$Line, [int]$Cursor)
    $seg = $Line.Substring(0, [Math]::Min([Math]::Max(0, $Cursor), $Line.Length))
    [regex]::Match($seg, '[^\s|;&()]*$').Length
}

function Test-WTSInputPending {
    # True when more keys are already waiting: then the popup update is skipped, the last key of the burst updates it.
    if (-not $script:WTS.Settings.performance.skipWhileTyping) { return $false }
    # Never skip more than 2 updates in a row, and only when the last update was slow: a wrong answer here must not hide the popup.
    if ($script:WTS.SkipRun -ge 2) { $script:WTS.SkipRun = 0; return $false }
    $last = $script:WTSPerf.Stages['popup']
    if ($last -and $last.Last -lt 25) { $script:WTS.SkipRun = 0; return $false }
    $pend = $false
    try { $pend = [bool][Console]::KeyAvailable } catch { }
    if ($pend) { $script:WTS.SkipRun = 1 + [int]$script:WTS.SkipRun } else { $script:WTS.SkipRun = 0 }
    return $pend
}

function Test-WTSPasting {
    # True while text is being PASTED (a burst of characters): the popup then stays hidden and is not updated per character,
    # because that is slow and would flicker. A paste is recognised by keys already waiting in the input queue, or by two keys
    # closer together than a person can type (performance.pasteGapMs, default 12 ms). It stays "pasting" while characters keep
    # arriving without a pause (pasteHoldMs, default 40 ms); the first key typed after the paste brings the popup back.
    # Called once per key press by the handlers (it also keeps the time of the previous key).
    $perf = $script:WTS.Settings.performance
    $now = Get-WTSTick
    $gap = 1000000.0
    if ($script:WTS.LastKeyTick -gt 0) { $gap = Get-WTSElapsedMs $script:WTS.LastKeyTick }
    $script:WTS.LastKeyTick = $now
    if ($perf -and $perf.pastePause -eq $false) { $script:WTS.Pasting = $false; return $false }
    $minGap = 12; $hold = 40
    try { if ($perf.pasteGapMs) { $minGap = [int]$perf.pasteGapMs }; if ($perf.pasteHoldMs) { $hold = [int]$perf.pasteHoldMs } } catch { }
    $pend = $false
    try { $pend = [bool][Console]::KeyAvailable } catch { }
    if ($script:WTS.Pasting) {
        if ($pend -or $gap -lt $hold) { return $true }
        $script:WTS.Pasting = $false
        return $false
    }
    if ($pend -or $gap -lt $minGap) { $script:WTS.Pasting = $true; return $true }
    return $false
}

function Invoke-WTSPaste {
    # Ctrl+V / Shift+Insert reaching PSReadLine (Windows Terminal normally pastes by itself: that case is caught by Test-WTSPasting).
    try { Hide-WTSPopup } catch { }
    $script:WTS.Pasting = $true
    $script:WTS.LastKeyTick = Get-WTSTick
    Step-WTSCounter 'Pasted'
    [Microsoft.PowerShell.PSConsoleReadLine]::Paste()
}

function Update-WTSPopup {
    [CmdletBinding()] param([switch]$Manual, [int]$ColDelta = 0, [string[]]$Include = @(), [switch]$All)
    $t0 = Get-WTSTick
    $script:WTS.Cwd = Get-WTSCwd
    [void](Sync-WTSToggleRequests)
    Sync-WTSSettings
    Update-WTSFolderSettings
    if (-not $script:WTS.Settings.enabled) { Hide-WTSPopup; return }
    $line = $null; $cursor = 0
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
    if ($null -eq $line) { $line = '' }
    if (-not $Manual) {
        if ($line.Length -eq 0 -or (Get-WTSWordLength $line $cursor) -lt [int]$script:WTS.Settings.minInputChars) {
            Hide-WTSPopup; return
        }
    }
    $script:WTS.Stale = $false
    $items = @(Get-WTSCandidates -Line $line -Cursor $cursor -Include $Include -All:$All)
    if ($items.Count -eq 0) { Hide-WTSPopup; return }
    if (-not $Manual -and $items.Count -eq 1) {
        $it = $items[0]
        if (($it.ReplacementIndex + $it.ReplacementLength) -le $line.Length -and
            $line.Substring($it.ReplacementIndex, $it.ReplacementLength) -ceq $it.InsertText) {
            Hide-WTSPopup; return    # already fully typed, nothing to add
        }
    }
    $anchor = Get-WTSAnchor -ReplacementIndex $items[0].ReplacementIndex -Cursor $cursor -ColDelta $ColDelta
    if (-not $anchor) { return }
    $script:WTS.Items = $items
    $script:WTS.Index = 0
    Show-WTSPopup -Items $items -Index 0 -Anchor $anchor
    Step-WTSCounter 'Completed'
    Add-WTSPerf 'popup' (Get-WTSElapsedMs $t0)
}

function Test-WTSPaused {
    # The eye button in the popup pauses automatic suggestions (Ctrl+Space still works).
    $ui = $script:WTS.Ui
    if ($ui -and $ui.Sync.Ready) { $script:WTS.Paused = [bool]$ui.Sync.Paused }
    [bool]$script:WTS.Paused
}

function Get-WTSToggleState {
    # The two on/off switches shown in the popup footer: F = fuzzy match, H = history. "On" means the provider
    # runs automatically on every key; manual (default) and off both show as off (Ctrl+Space still asks manual ones).
    $r = @{ Fuzzy = $false; History = $false }
    try {
        foreach ($n in 'Fuzzy', 'History') {
            $p = $script:WTSProviders | Where-Object { $_.Name -eq ($n + 'Provider') } | Select-Object -First 1
            if ($p -and $p.Mode -eq 'auto') { $r[$n] = $true }
        }
    } catch { }
    $r
}

function Set-WTSProviderToggle {
    # Switches FuzzyProvider / HistoryProvider on (auto) or off for this tab. Returns $true when the state changed.
    param([string]$Name, [bool]$On)
    $p = $script:WTSProviders | Where-Object { $_.Name -eq $Name } | Select-Object -First 1
    if (-not $p) { return $false }
    $new = if ($On) { 'auto' } else { 'off' }
    if ($p.Mode -eq $new) { return $false }
    Set-WTSProviderMode $p $new
    if ($On) { $script:WTSPerf.Over[$Name] = 0; [void]$script:WTSPerf.Demoted.Remove($Name) }
    $script:WTSFuzzyCache.Word = ''
    $true
}

function Sync-WTSToggleRequests {
    # The F / H buttons of the popup only set a wish ($sync.WantFuzzy / WantHistory); it is applied here, on the shell thread.
    $ui = $script:WTS.Ui
    $changed = $false
    if ($ui -and $ui.Sync.Ready) {
        foreach ($n in 'Fuzzy', 'History') {
            $v = $ui.Sync['Want' + $n]
            if ($null -ne $v) {
                $ui.Sync['Want' + $n] = $null
                if (Set-WTSProviderToggle ($n + 'Provider') ([bool]$v)) { $changed = $true }
            }
        }
    }
    $changed
}

function Test-WTSPopupOpen {
    param([switch]$Refresh)
    $ui = $script:WTS.Ui
    $clicked = $false
    try { $clicked = [bool]($ui -and $null -ne $ui.Sync.ClickIndex -and [int]$ui.Sync.ClickIndex -ge 0) } catch { }
    if ($script:WTS.Stale -and -not $clicked) {
        # the list on screen is from before keys that were skipped: close it, the key then does its normal job
        # (not when an item was clicked in the popup: the click is on exactly the list that is shown)
        $script:WTS.Stale = $false
        Hide-WTSPopup
        return $false
    }
    $script:WTS.Stale = $false
    $open = [bool]($script:WTS.Visible -and $ui -and -not $ui.Sync.Hidden)
    if ($open -and (Sync-WTSToggleRequests) -and $Refresh) {
        # F / H clicked in the popup, then Up/Down: show the new list first
        Update-WTSPopup -Manual
        $open = [bool]($script:WTS.Visible -and -not $ui.Sync.Hidden)
    }
    if ($open) {
        # An item clicked with the mouse in the popup becomes the selected item.
        $ci = $ui.Sync.ClickIndex
        if ($null -ne $ci -and [int]$ci -ge 0) {
            if ([int]$ci -lt $script:WTS.Items.Count) { $script:WTS.Index = [int]$ci }
            $ui.Sync.ClickIndex = -1
        }
    }
    $open
}

function Move-WTSSelection {
    param([int]$Delta)
    $n = $script:WTS.Items.Count
    if ($n -eq 0) { return }
    $i = ($script:WTS.Index + $Delta) % $n
    if ($i -lt 0) { $i += $n }
    $script:WTS.Index = $i
    Select-WTSPopupIndex -Index $i
}

function Complete-WTSSelected {
    $items = $script:WTS.Items
    if ($items.Count -eq 0) { Hide-WTSPopup; return }
    $it = $items[$script:WTS.Index]
    Hide-WTSPopup
    if ([string]$it.Kind -eq 'Info') { return }     # the on/off note of Ctrl+F / Ctrl+H: nothing to insert
    $line = $null; $cursor = 0
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
    $start = [int]$it.ReplacementIndex; $len = [int]$it.ReplacementLength
    if ($start + $len -gt $line.Length) { return }
    [Microsoft.PowerShell.PSConsoleReadLine]::Replace($start, $len, [string]$it.InsertText)
    [Microsoft.PowerShell.PSConsoleReadLine]::SetCursorPosition($start + ([string]$it.InsertText).Length)
    try { Add-WTSUsage -Item $it -Line $line -Cursor $start } catch { Write-WTSLog "usage: $_" }
}

#------------------------------------------------------------------------------
# Key handler bodies (wrapped: a handler must never throw or write output)
#------------------------------------------------------------------------------
function Invoke-WTSManual {
    # Ctrl+Space: every provider, including the ones that are switched off / manual.
    try { Update-WTSPopup -Manual -All } catch { Write-WTSLog "Manual: $_ $($_.ScriptStackTrace)" }
}

function Invoke-WTSToggle {
    # Ctrl+F / Ctrl+H: switch the fuzzy / history provider on or off for this tab and refresh the popup.
    # On = asked on every key (and this press shows its results at once); off = not asked (Ctrl+Space still asks it).
    param([string]$Provider)
    try {
        $p = $script:WTSProviders | Where-Object { $_.Name -eq $Provider } | Select-Object -First 1
        if (-not $p) { return }
        $on = ($p.Mode -ne 'auto')
        [void](Set-WTSProviderToggle $Provider $on)
        $inc = if ($on) { @($Provider) } else { @() }      # first press after "on": History also lists lines that merely contain the text
        Update-WTSPopup -Manual -Include $inc
        if (-not $script:WTS.Visible) {
            # nothing to list: show a one-line note so that the press is not silent (picking it changes nothing)
            $label = if ($Provider -eq 'FuzzyProvider') { 'Fuzzy match' } else { 'History' }
            $line = $null; $cursor = 0
            [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
            $anchor = Get-WTSAnchor -ReplacementIndex $cursor -Cursor $cursor -ColDelta 0
            if ($anchor) {
                $note = [pscustomobject]@{
                    Display = ($label + ': ' + $(if ($on) { 'ON' } else { 'OFF' })); InsertText = ''
                    ReplacementIndex = $cursor; ReplacementLength = 0; Kind = 'Info'; Score = 0.0; Provider = 'WTS'
                    Tooltip = ($label + ' is now ' + $(if ($on) { 'ON' } else { 'OFF' }) + ' in this tab. Ctrl+F toggles fuzzy match, Ctrl+H toggles history; the F and H buttons in the popup footer show the state. Change the default in the Settings window.')
                }
                $script:WTS.Items = @($note); $script:WTS.Index = 0
                Show-WTSPopup -Items $script:WTS.Items -Index 0 -Anchor $anchor
            }
        }
    } catch { Write-WTSLog "Toggle $Provider : $_ $($_.ScriptStackTrace)" }
}

function Invoke-WTSHousekeeping {
    # Called when you press Enter (you are waiting for the command anyway): cheap refreshes that must not happen while typing.
    try {
        $now = [DateTime]::UtcNow
        if (($now - $script:WTSSnapStamp).TotalSeconds -gt 30) { [void](Update-WTSSnapshot) }
        Request-WTSHistory
        $cwd = Get-WTSCwd
        if ($cwd) { $script:WTS.Cwd = $cwd; if (Get-WTSGitRoot $cwd) { [void](Get-WTSGitInfo $cwd) } }
    } catch { Write-WTSLog "housekeeping: $_" }
}

function Invoke-WTSChar {
    param($Key, $Arg)
    [Microsoft.PowerShell.PSConsoleReadLine]::Insert([string]$Key.KeyChar)
    $script:WTSPerf.Counter.Pressed++
    try {
        if (Test-WTSPasting) { Step-WTSCounter 'Pasted'; if ($script:WTS.Visible) { Hide-WTSPopup }; return }
        if (($script:WTS.Settings.autoTrigger -and -not (Test-WTSPaused)) -or $script:WTS.Visible) {
            if (Test-WTSInputPending) { $script:WTSPerf.Counter.Skipped++; if ($script:WTS.Visible) { $script:WTS.Stale = $true }; return }
            $t0 = Get-WTSTick
            Update-WTSPopup -ColDelta 1
            Add-WTSPerf 'key' (Get-WTSElapsedMs $t0)
        }
    } catch { Write-WTSLog "Char: $_ $($_.ScriptStackTrace)" }
}

function Invoke-WTSSpace {
    [Microsoft.PowerShell.PSConsoleReadLine]::Insert(' ')
    try { Hide-WTSPopup } catch { }
}

function Invoke-WTSBackspace {
    param($Key, $Arg)
    [Microsoft.PowerShell.PSConsoleReadLine]::BackwardDeleteChar($Key, $Arg)
    try {
        if (Test-WTSPasting) { if ($script:WTS.Visible) { Hide-WTSPopup }; return }
        if ($script:WTS.Visible -or ($script:WTS.Settings.autoTrigger -and -not (Test-WTSPaused))) {
            if (Test-WTSInputPending) { $script:WTSPerf.Counter.Skipped++; if ($script:WTS.Visible) { $script:WTS.Stale = $true }; return }
            Update-WTSPopup -ColDelta -1
        }
    } catch { Write-WTSLog "Backspace: $_" }
}

function Invoke-WTSUp {
    if (Test-WTSPopupOpen -Refresh) { Move-WTSSelection -1; return }
    [Microsoft.PowerShell.PSConsoleReadLine]::PreviousHistory()
}

function Invoke-WTSDown {
    if (Test-WTSPopupOpen -Refresh) { Move-WTSSelection 1; return }
    [Microsoft.PowerShell.PSConsoleReadLine]::NextHistory()
}

function Invoke-WTSEnter {
    if (Test-WTSPopupOpen) {
        # Enter takes what is typed and runs it (default): the popup is only closed. Tab or a double-click in the popup completes
        # with the highlighted item. Setting enterCompletes = true brings back the old behaviour (Enter inserts the highlighted item first).
        if ($script:WTS.Settings.enterCompletes -eq $true) {
            $it = $script:WTS.Items[$script:WTS.Index]
            $line = $null; $cursor = 0
            [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
            $same = $it -and ($it.ReplacementIndex + $it.ReplacementLength) -le $line.Length -and
                    ($line.Substring($it.ReplacementIndex, $it.ReplacementLength) -ceq $it.InsertText)
            if (-not $same) { Complete-WTSSelected; return }
        }
        Hide-WTSPopup
    }
    Invoke-WTSHousekeeping
    [Microsoft.PowerShell.PSConsoleReadLine]::AcceptLine()
}

function Invoke-WTSTab {
    if ($env:WTS_DEBUG) { Write-WTSLog ('tab: visible={0} stale={1} clickIndex={2} index={3}' -f $script:WTS.Visible, $script:WTS.Stale, $(try { $script:WTS.Ui.Sync.ClickIndex } catch { '?' }), $script:WTS.Index) }
    if (Test-WTSPopupOpen) { Complete-WTSSelected; return }
    [Microsoft.PowerShell.PSConsoleReadLine]::TabCompleteNext()
}

function Invoke-WTSEscape {
    if (Test-WTSPopupOpen) { Hide-WTSPopup; return }
    [Microsoft.PowerShell.PSConsoleReadLine]::RevertLine()
}

function Invoke-WTSHideThen {
    param([string]$Method)
    Hide-WTSPopup
    switch ($Method) {
        'BackwardChar'     { [Microsoft.PowerShell.PSConsoleReadLine]::BackwardChar() }
        'ForwardChar'      { [Microsoft.PowerShell.PSConsoleReadLine]::ForwardChar() }
        'CopyOrCancelLine' { [Microsoft.PowerShell.PSConsoleReadLine]::CopyOrCancelLine() }
    }
}

#------------------------------------------------------------------------------
# Enable / Disable
#------------------------------------------------------------------------------
function Register-WTSKeyHandlers {
    $kb = $script:WTS.Settings.keyBindings
    $defs = @(
        @{ Chord = $kb.open;      Name = 'Open';      Script = { Invoke-WTSManual } },
        @{ Chord = $kb.fuzzy;     Name = 'Fuzzy';     Script = { Invoke-WTSToggle 'FuzzyProvider' } },
        @{ Chord = $kb.history;   Name = 'History';   Script = { Invoke-WTSToggle 'HistoryProvider' } },
        @{ Chord = 'UpArrow';     Name = 'Up';        Script = { Invoke-WTSUp } },
        @{ Chord = 'DownArrow';   Name = 'Down';      Script = { Invoke-WTSDown } },
        @{ Chord = 'Enter';       Name = 'Enter';     Script = { Invoke-WTSEnter } },
        @{ Chord = 'Tab';         Name = 'Tab';       Script = { Invoke-WTSTab } },
        @{ Chord = 'Escape';      Name = 'Escape';    Script = { Invoke-WTSEscape } },
        @{ Chord = 'LeftArrow';   Name = 'Left';      Script = { Invoke-WTSHideThen 'BackwardChar' } },
        @{ Chord = 'RightArrow';  Name = 'Right';     Script = { Invoke-WTSHideThen 'ForwardChar' } },
        @{ Chord = 'Ctrl+c';      Name = 'Cancel';    Script = { Invoke-WTSHideThen 'CopyOrCancelLine' } },
        @{ Chord = 'Ctrl+v';      Name = 'Paste';     Script = { Invoke-WTSPaste } },
        @{ Chord = 'Shift+Insert'; Name = 'Paste2';   Script = { Invoke-WTSPaste } },
        @{ Chord = 'Spacebar';    Name = 'Space';     Script = { Invoke-WTSSpace } },
        @{ Chord = 'Backspace';   Name = 'Backspace'; Script = { param($key, $arg) Invoke-WTSBackspace $key $arg } }
    )
    $ok = 0
    $script:WTS.OrigChords = @{}
    try {
        $bound = @(Get-PSReadLineKeyHandler -Bound -ErrorAction SilentlyContinue)
        foreach ($c in @($kb.fuzzy, $kb.history)) {
            if (-not $c) { continue }
            $h = $bound | Where-Object { $_.Key -ieq $c } | Select-Object -First 1
            $script:WTS.OrigChords[$c] = $(if ($h) { [string]$h.Function } else { '' })
        }
    } catch { }
    foreach ($d in $defs) {
        if (-not $d.Chord) { continue }
        try {
            Set-PSReadLineKeyHandler -Chord $d.Chord -ScriptBlock $d.Script `
                -BriefDescription "WTS $($d.Name)" -Description "WTS $($d.Name)"
            $script:WTS.Chords += $d.Chord; $ok++
        } catch { Write-Warning "WTS: could not bind '$($d.Chord)': $_" }
    }
    # Printable characters: insert, then refresh the popup.
    $chars = @([char[]](97..122)) + @([char[]](65..90)) + @([char[]](48..57)) + @('-', '_', '.', '\', '/', ':', '$', '~')
    $charHandler = { param($key, $arg) Invoke-WTSChar $key $arg }
    foreach ($ch in $chars) {
        try {
            Set-PSReadLineKeyHandler -Chord ([string]$ch) -ScriptBlock $charHandler `
                -BriefDescription 'WTS Char' -Description 'WTS Char'
            $script:WTS.Chords += [string]$ch
        } catch { }
    }
    return $ok
}

function WTS-Enable {
    [CmdletBinding()] param()
    if ($Host.Name -ne 'ConsoleHost') {
        Write-Warning "WTS needs a console host (PowerShell in Windows Terminal), not '$($Host.Name)'."
        return
    }
    Import-Module PSReadLine -ErrorAction Stop
    [void](WTS-ImportSettings)
    if (-not (Start-WTSUi)) { return }
    $script:WTS.Chords = @()
    $ok = Register-WTSKeyHandlers
    $script:WTS.Enabled = $true
    $script:WTS.LastSettingsCheck = [DateTime]::UtcNow
    # Slow things go to the background worker (catalog, command names, history); the completer is warmed up here once.
    try { Start-WTSBackground } catch { Write-WTSLog "background: $_" }
    try { [void][System.Management.Automation.CommandCompletion]::CompleteInput('Get-Chi', 7, $null) } catch { }
    try { Import-WTSUsage } catch { }
    $kbn = $script:WTS.Settings.keyBindings
    Write-Host "WTS enabled ($ok key handlers). Just type, or press $($kbn.open) for everything, $($kbn.fuzzy) fuzzy, $($kbn.history) history." -ForegroundColor Cyan
    Write-Host '  WTS - original idea and base code by OSden GK init. Noncommercial license, see LICENSE.' -ForegroundColor DarkGray
}

function WTS-Disable {
    [CmdletBinding()] param()
    $script:WTS.Enabled = $false
    Hide-WTSPopup
    $restore = @{
        'UpArrow' = 'PreviousHistory'; 'DownArrow' = 'NextHistory'; 'Enter' = 'AcceptLine'
        'Tab' = 'TabCompleteNext'; 'Escape' = 'RevertLine'; 'LeftArrow' = 'BackwardChar'
        'RightArrow' = 'ForwardChar'; 'Ctrl+c' = 'CopyOrCancelLine'; 'Spacebar' = 'SelfInsert'
        'Backspace' = 'BackwardDeleteChar'; 'Ctrl+Spacebar' = 'MenuComplete'; 'Ctrl+v' = 'Paste'; 'Shift+Insert' = 'Paste'
    }
    foreach ($chord in ($script:WTS.Chords | Select-Object -Unique)) {
        if ($script:WTS.OrigChords.ContainsKey($chord)) {
            $orig = [string]$script:WTS.OrigChords[$chord]
            try { if ($orig) { Set-PSReadLineKeyHandler -Chord $chord -Function $orig } else { Remove-PSReadLineKeyHandler -Chord $chord } } catch { }
            continue
        }
        $fn = if ($restore.ContainsKey($chord)) { $restore[$chord] } elseif ($chord -ieq $script:WTS.Settings.keyBindings.open) { 'MenuComplete' } else { 'SelfInsert' }
        try { Set-PSReadLineKeyHandler -Chord $chord -Function $fn } catch { }
    }
    $script:WTS.Chords = @()
    Stop-WTSUi
    Stop-WTSWorker
    try { Save-WTSUsage } catch { }
    Write-Host 'WTS disabled.' -ForegroundColor DarkGray
}

function WTS-Switch {
    <#
    .SYNOPSIS
    Toggles WTS in the current Windows Terminal tab: enabled -> disabled, disabled -> enabled.
    .DESCRIPTION
    Alias: WTS-Tog (short name for the same command).
    #>
    [CmdletBinding()] param()
    if ($script:WTS.Enabled) { WTS-Disable } else { WTS-Enable }
}
Set-Alias -Name WTS-Tog -Value WTS-Switch -Scope Script

#------------------------------------------------------------------------------
# Diagnostics
#------------------------------------------------------------------------------
function WTS-Status {
    $psr = Get-Module PSReadLine
    [pscustomobject]@{
        Enabled      = $script:WTS.Enabled
        AutoTrigger  = $script:WTS.Settings.autoTrigger
        UseTerminalTheme = $script:WTS.Settings.useTerminalTheme
        PopupTheme   = $script:WTS.Settings.popupTheme
        Icons        = $script:WTS.Settings.icons
        TerminalFont = $script:WTS.FontFace
        Paused       = $script:WTS.Paused
        UiRunning    = [bool]($script:WTS.Ui -and $script:WTS.Ui.Sync.Ready)
        UiError      = if ($script:WTS.Ui) { $script:WTS.Ui.Sync.Error } else { $null }
        PopupVisible = $script:WTS.Visible
        Providers    = (WTS-GetProvider | ForEach-Object Name) -join ', '
        PowerShell   = $PSVersionTable.PSVersion.ToString()
        PSReadLine   = if ($psr) { $psr.Version.ToString() } else { 'not loaded' }
        Host         = $Host.Name
        OpenKey      = $script:WTS.Settings.keyBindings.open
        Handlers     = ($script:WTS.Chords | Select-Object -Unique).Count
        SettingsFile = $script:WTS.SettingsPath
        TerminalTheme = if ($script:WTS.ThemeName) { $script:WTS.ThemeName } else { '(off)' }
        Learning     = $script:WTS.Settings.learning
        HighlightMatch = $script:WTS.Settings.highlightMatch
        Snippets     = @($script:WTS.Settings.snippets.Keys).Count
        FolderRules  = @($script:WTS.FolderRules).Count
        Profile      = $(try { (Get-WTSProfileName).Name } catch { '' })
        LastLog      = $script:WTS.LastLog
        Worker       = $(if (Test-WTSWorkerReady) { 'running' } elseif ($script:WTS.Worker) { 'starting' } else { 'off (compat mode)' })
        ProviderModes = ((WTS-GetProvider | ForEach-Object { "$($_.Name)=$($_.Mode)" }) -join ', ')
        FuzzyKey     = $script:WTS.Settings.keyBindings.fuzzy
        HistoryKey   = $script:WTS.Settings.keyBindings.history
    }
}

function WTS-CompletionTest {
    [CmdletBinding()] param([string]$Line = 'Get-Chi', [switch]$All)
    if (-not $script:WTS.Settings) { [void](WTS-ImportSettings) }
    $script:WTS.Cwd = Get-WTSCwd
    Get-WTSCandidates -Line $Line -Cursor $Line.Length -All:$All | Select-Object Display, Kind, ReplacementIndex, ReplacementLength, Provider
}

function WTS-PopupTest {
    [CmdletBinding()] param([int]$Seconds = 5)
    if (-not $script:WTS.Settings) { [void](WTS-ImportSettings) }
    $sample = 'Get-Command', 'Get-Help', 'Get-ChildItem', 'Get-Content', 'Get-Process' | ForEach-Object {
        [pscustomobject]@{ Display = $_; InsertText = $_; ReplacementIndex = 0; ReplacementLength = 0; Tooltip = "Sample tooltip for $_"; Kind = 'Command'; Score = 1; Provider = 'Test' }
    }
    $anchor = Get-WTSAnchor -ReplacementIndex 0 -Cursor 0
    if (-not $anchor) { Write-Warning 'Could not locate the terminal window.'; return }
    Show-WTSPopup -Items $sample -Index 0 -Anchor $anchor
    Write-Host "Test popup shown for $Seconds s (it should appear just below the cursor)." -ForegroundColor Green
    Start-Sleep -Seconds $Seconds
    Hide-WTSPopup
}
