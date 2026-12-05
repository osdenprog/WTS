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
}

function Sync-WTSSettings {
    # Reload settings when the file changed (checked at most every 1.5 s).
    $now = [DateTime]::UtcNow
    if (($now - $script:WTS.LastSettingsCheck).TotalMilliseconds -lt 1500) { return }
    $script:WTS.LastSettingsCheck = $now
    try {
        $reload = $false
        if ($script:WTS.WtPath -and (Test-Path -LiteralPath $script:WTS.WtPath)) {
            if ((Get-Item -LiteralPath $script:WTS.WtPath).LastWriteTimeUtc -ne $script:WTS.WtStamp) { $reload = $true }
        }
        $path = Get-WTSSettingsPath
        if ($reload) { [void](Import-WTSSettings); Stop-WTSUi }
        elseif ($path) {
            $stamp = (Get-Item -LiteralPath $path).LastWriteTimeUtc
            if ($stamp -ne $script:WTS.SettingsStamp -or $path -ne $script:WTS.SettingsPath) {
                [void](Import-WTSSettings)
                Stop-WTSUi      # restarted lazily with the new theme on next show
            }
        }
    } catch { Write-WTSLog "Sync-WTSSettings: $_" }
}

function Get-WTSCandidates {
    [CmdletBinding()] param([string]$Line, [int]$Cursor)
    $all = [System.Collections.Generic.List[object]]::new()
    $seq = 0
    foreach ($p in (Get-WTSProvider)) {
        try {
            foreach ($x in @(& $p.GetCompletions $Line $Cursor)) {
                if ($null -eq $x) { continue }
                Add-Member -InputObject $x -NotePropertyName Order -NotePropertyValue $seq -Force
                $seq++
                $all.Add($x)
            }
        } catch { Write-WTSLog "provider $($p.Name): $_" }
    }
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $uniq = foreach ($x in ($all | Sort-Object @{ Expression = 'Score'; Descending = $true }, @{ Expression = 'Order'; Descending = $false })) {
        if ($seen.Add([string]$x.InsertText)) { $x }
    }
    @($uniq | Select-Object -First ([int]$script:WTS.Settings.maxItems))
}

function Get-WTSWordLength {
    param([string]$Line, [int]$Cursor)
    $seg = $Line.Substring(0, [Math]::Min([Math]::Max(0, $Cursor), $Line.Length))
    [regex]::Match($seg, '[^\s|;&()]*$').Length
}

function Update-WTSPopup {
    [CmdletBinding()] param([switch]$Manual, [int]$ColDelta = 0)
    Sync-WTSSettings
    if (-not $script:WTS.Settings.enabled) { Hide-WTSPopup; return }
    $line = $null; $cursor = 0
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
    if ($null -eq $line) { $line = '' }
    if (-not $Manual) {
        if ($line.Length -eq 0 -or (Get-WTSWordLength $line $cursor) -lt [int]$script:WTS.Settings.minInputChars) {
            Hide-WTSPopup; return
        }
    }
    $items = @(Get-WTSCandidates -Line $line -Cursor $cursor)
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
}

function Test-WTSPaused {
    # The eye button in the popup pauses automatic suggestions (Ctrl+Space still works).
    $ui = $script:WTS.Ui
    if ($ui -and $ui.Sync.Ready) { $script:WTS.Paused = [bool]$ui.Sync.Paused }
    [bool]$script:WTS.Paused
}

function Test-WTSPopupOpen {
    $ui = $script:WTS.Ui
    $open = [bool]($script:WTS.Visible -and $ui -and -not $ui.Sync.Hidden)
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
    $line = $null; $cursor = 0
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
    $start = [int]$it.ReplacementIndex; $len = [int]$it.ReplacementLength
    if ($start + $len -gt $line.Length) { return }
    [Microsoft.PowerShell.PSConsoleReadLine]::Replace($start, $len, [string]$it.InsertText)
    [Microsoft.PowerShell.PSConsoleReadLine]::SetCursorPosition($start + ([string]$it.InsertText).Length)
}

#------------------------------------------------------------------------------
# Key handler bodies (wrapped: a handler must never throw or write output)
#------------------------------------------------------------------------------
function Invoke-WTSManual {
    try { Update-WTSPopup -Manual } catch { Write-WTSLog "Manual: $_ $($_.ScriptStackTrace)" }
}

function Invoke-WTSChar {
    param($Key, $Arg)
    [Microsoft.PowerShell.PSConsoleReadLine]::Insert([string]$Key.KeyChar)
    try {
        if (($script:WTS.Settings.autoTrigger -and -not (Test-WTSPaused)) -or $script:WTS.Visible) { Update-WTSPopup -ColDelta 1 }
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
        if ($script:WTS.Visible -or ($script:WTS.Settings.autoTrigger -and -not (Test-WTSPaused))) { Update-WTSPopup -ColDelta -1 }
    } catch { Write-WTSLog "Backspace: $_" }
}

function Invoke-WTSUp {
    if (Test-WTSPopupOpen) { Move-WTSSelection -1; return }
    [Microsoft.PowerShell.PSConsoleReadLine]::PreviousHistory()
}

function Invoke-WTSDown {
    if (Test-WTSPopupOpen) { Move-WTSSelection 1; return }
    [Microsoft.PowerShell.PSConsoleReadLine]::NextHistory()
}

function Invoke-WTSEnter {
    if (Test-WTSPopupOpen) {
        # If the highlighted item is already exactly what's typed, Enter runs the line.
        $it = $script:WTS.Items[$script:WTS.Index]
        $line = $null; $cursor = 0
        [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
        $same = $it -and ($it.ReplacementIndex + $it.ReplacementLength) -le $line.Length -and
                ($line.Substring($it.ReplacementIndex, $it.ReplacementLength) -ceq $it.InsertText)
        if (-not $same) { Complete-WTSSelected; return }
        Hide-WTSPopup
    }
    [Microsoft.PowerShell.PSConsoleReadLine]::AcceptLine()
}

function Invoke-WTSTab {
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
        @{ Chord = 'UpArrow';     Name = 'Up';        Script = { Invoke-WTSUp } },
        @{ Chord = 'DownArrow';   Name = 'Down';      Script = { Invoke-WTSDown } },
        @{ Chord = 'Enter';       Name = 'Enter';     Script = { Invoke-WTSEnter } },
        @{ Chord = 'Tab';         Name = 'Tab';       Script = { Invoke-WTSTab } },
        @{ Chord = 'Escape';      Name = 'Escape';    Script = { Invoke-WTSEscape } },
        @{ Chord = 'LeftArrow';   Name = 'Left';      Script = { Invoke-WTSHideThen 'BackwardChar' } },
        @{ Chord = 'RightArrow';  Name = 'Right';     Script = { Invoke-WTSHideThen 'ForwardChar' } },
        @{ Chord = 'Ctrl+c';      Name = 'Cancel';    Script = { Invoke-WTSHideThen 'CopyOrCancelLine' } },
        @{ Chord = 'Spacebar';    Name = 'Space';     Script = { Invoke-WTSSpace } },
        @{ Chord = 'Backspace';   Name = 'Backspace'; Script = { param($key, $arg) Invoke-WTSBackspace $key $arg } }
    )
    $ok = 0
    foreach ($d in $defs) {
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

function Enable-WTS {
    [CmdletBinding()] param()
    if ($Host.Name -ne 'ConsoleHost') {
        Write-Warning "WTS needs a console host (PowerShell in Windows Terminal), not '$($Host.Name)'."
        return
    }
    Import-Module PSReadLine -ErrorAction Stop
    [void](Import-WTSSettings)
    if (-not (Start-WTSUi)) { return }
    $script:WTS.Chords = @()
    $ok = Register-WTSKeyHandlers
    $script:WTS.Enabled = $true
    $script:WTS.LastSettingsCheck = [DateTime]::UtcNow
    # Warm up the completer so the first popup is not slow.
    try { [void][System.Management.Automation.CommandCompletion]::CompleteInput('Get-Chi', 7, $null) } catch { }
    Write-Host "WTS enabled ($ok key handlers). Press $($script:WTS.Settings.keyBindings.open) or just type." -ForegroundColor Cyan
    Write-Host '  WTS - original idea and base code by OSden GK init. Noncommercial license, see LICENSE.' -ForegroundColor DarkGray
}

function Disable-WTS {
    [CmdletBinding()] param()
    $script:WTS.Enabled = $false
    Hide-WTSPopup
    $restore = @{
        'UpArrow' = 'PreviousHistory'; 'DownArrow' = 'NextHistory'; 'Enter' = 'AcceptLine'
        'Tab' = 'TabCompleteNext'; 'Escape' = 'RevertLine'; 'LeftArrow' = 'BackwardChar'
        'RightArrow' = 'ForwardChar'; 'Ctrl+c' = 'CopyOrCancelLine'; 'Spacebar' = 'SelfInsert'
        'Backspace' = 'BackwardDeleteChar'; 'Ctrl+Spacebar' = 'MenuComplete'
    }
    foreach ($chord in ($script:WTS.Chords | Select-Object -Unique)) {
        $fn = if ($restore.ContainsKey($chord)) { $restore[$chord] } elseif ($chord -ieq $script:WTS.Settings.keyBindings.open) { 'MenuComplete' } else { 'SelfInsert' }
        try { Set-PSReadLineKeyHandler -Chord $chord -Function $fn } catch { }
    }
    $script:WTS.Chords = @()
    Stop-WTSUi
    Write-Host 'WTS disabled.' -ForegroundColor DarkGray
}

function Switch-WTS {
    <#
    .SYNOPSIS
    Toggles WTS in the current Windows Terminal tab: enabled -> disabled, disabled -> enabled.
    .DESCRIPTION
    Alias: Tog-WTS. "Switch" is the approved PowerShell verb; "Tog" is provided as an alias.
    #>
    [CmdletBinding()] param()
    if ($script:WTS.Enabled) { Disable-WTS } else { Enable-WTS }
}
Set-Alias -Name Tog-WTS -Value Switch-WTS -Scope Script

#------------------------------------------------------------------------------
# Diagnostics
#------------------------------------------------------------------------------
function Get-WTSStatus {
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
        Providers    = (Get-WTSProvider | ForEach-Object Name) -join ', '
        PowerShell   = $PSVersionTable.PSVersion.ToString()
        PSReadLine   = if ($psr) { $psr.Version.ToString() } else { 'not loaded' }
        Host         = $Host.Name
        OpenKey      = $script:WTS.Settings.keyBindings.open
        Handlers     = ($script:WTS.Chords | Select-Object -Unique).Count
        SettingsFile = $script:WTS.SettingsPath
        TerminalTheme = if ($script:WTS.ThemeName) { $script:WTS.ThemeName } else { '(off)' }
    }
}

function Test-WTSCompletion {
    [CmdletBinding()] param([string]$Line = 'Get-Chi')
    if (-not $script:WTS.Settings) { [void](Import-WTSSettings) }
    Get-WTSCandidates -Line $Line -Cursor $Line.Length | Select-Object Display, Kind, ReplacementIndex, ReplacementLength, Provider
}

function Test-WTSPopup {
    [CmdletBinding()] param([int]$Seconds = 5)
    if (-not $script:WTS.Settings) { [void](Import-WTSSettings) }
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
