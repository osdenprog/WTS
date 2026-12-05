# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - WTS provider (on by default)
# Shows help for WTS itself in the popup: type  WTS  or  WTS-  (or part of a command name such as
# "Status") and point at a command to read what it does, its usage, parameters and examples in the
# description panel. After  WTS  (or  WTS-Invoke) and a space it lists the command line options
# (--update, --uninstall, ...).
# Turn it off with:  WTS-SetProviderEnabled -Name 'WTSProvider' -Disable
# To add help for another WTS command, add one line to Get-WTSHelpCatalog below.
#------------------------------------------------------------------------------

function Get-WTSHelpCatalog {
    # Name | Alias | Synopsis | Usage | Parameters | Examples | Notes     (lines separated with ~)
    $rows = @(
        @('WTS-Enable', '', 'Turn WTS on in the current Windows Terminal tab.',
          'WTS-Enable', '(none)',
          'WTS-Enable',
          'Needs PowerShell in Windows Terminal (ConsoleHost). Loads the settings, starts the popup and registers the key handlers. Then just type, or press Ctrl+Space.'),
        @('WTS-Disable', '', 'Turn WTS off in the current tab and restore the normal PSReadLine keys.',
          'WTS-Disable', '(none)',
          'WTS-Disable',
          'Use WTS-Switch (alias WTS-Tog) to toggle between on and off.'),
        @('WTS-Switch', 'WTS-Tog', 'Toggle WTS in the current tab: on becomes off, off becomes on.',
          'WTS-Switch    (or the short alias  WTS-Tog)', '(none)',
          'WTS-Tog',
          'The eye button in the popup footer only pauses automatic suggestions; this command really enables or disables WTS.'),
        @('WTS-Tog', 'alias of WTS-Switch', 'Short name for WTS-Switch: toggles WTS on or off in the current tab.',
          'WTS-Tog', '(none)',
          'WTS-Tog',
          'Same as WTS-Switch.'),
        @('WTS-Status', '', 'Show the state of WTS: enabled, paused, theme, icons, providers, key and settings file.',
          'WTS-Status', '(none)',
          'WTS-Status | Format-List',
          'Handy when something does not work: UiRunning and UiError show whether the popup thread started.'),
        @('WTS-Invoke', 'WTS', 'WTS command line: install, update, uninstall, version, help (runs Install-WTS.ps1).',
          'WTS [options]    or    WTS-Invoke [options]', '--update  --install  --uninstall  --purge  --profile  --ref <name>  --force  --quiet  --no-progress  -V/--version  -h/--help',
          'WTS --update~WTS --update --force~WTS --version~WTS --uninstall --purge',
          'Type  WTS  and a space to see all options in this popup. --update compares every file with GitHub (GitHub wins) and lists updated/new/deleted files; it also removes old leftovers (old module names, old Install.ps1) and refreshes the WTS block in your profile. Needs the copy of Install-WTS.ps1 kept in the WTS module folder.'),
        @('WTS-About', '', 'Open the About window: version, author and license.',
          'WTS-About', '(none)',
          'WTS-About',
          'The same window opens from the info button in the popup footer.'),
        @('WTS-Settings', '', 'Open the WTS settings window (font size, zoom, resizable popup, theme, icons, ...).',
          'WTS-Settings', '(none)',
          'WTS-Settings',
          'The same window opens from the gear button in the popup footer. Settings are saved in %APPDATA%\WTS\settings.json.'),
        @('WTS-PopupTest', '', 'Show a sample popup for a few seconds to check that the window works.',
          'WTS-PopupTest [-Seconds <int>]', '-Seconds  how long to show the popup (default 5)',
          'WTS-PopupTest -Seconds 10',
          'If nothing appears, run WTS-Status and look at UiError.'),
        @('WTS-CompletionTest', '', 'Print the suggestions WTS would give for a line of text (no popup).',
          'WTS-CompletionTest [-Line <string>]', '-Line  the text to complete (default Get-Chi)',
          'WTS-CompletionTest -Line ''git ch''',
          'Shows Display, Kind, replacement range and which provider produced each item.'),
        @('WTS-GetProvider', '', 'List the enabled completion providers (or one provider by name).',
          'WTS-GetProvider [-Name <string>]', '-Name  show this provider even when it is disabled',
          'WTS-GetProvider~WTS-GetProvider -Name CmdCommandProvider',
          'Built in: PowerShellCommandProvider (on), WTSProvider (on), CmdCommandProvider (off).'),
        @('WTS-SetProviderEnabled', '', 'Turn a completion provider on or off.',
          'WTS-SetProviderEnabled -Name <string> [-Enable] [-Disable]', '-Name  provider name   -Enable  turn on (default)   -Disable  turn off',
          'WTS-SetProviderEnabled -Name CmdCommandProvider -Enable~WTS-SetProviderEnabled -Name WTSProvider -Disable',
          'Applies to the current session only.'),
        @('WTS-RegisterProvider', '', 'Add your own completion provider (extension point).',
          'WTS-RegisterProvider -Name <string> -GetCompletions <scriptblock> [-Enable]', '-Name  unique name   -GetCompletions  scriptblock param($line,$cursor) returning items   -Enable  turn on at once',
          'WTS-RegisterProvider -Name Mine -Enable -GetCompletions { param($line,$cursor) ... }',
          'Each item needs Display, InsertText, ReplacementIndex, ReplacementLength, Tooltip, Kind, Score, Provider. The Tooltip is shown in the description panel.'),
        @('WTS-UnregisterProvider', '', 'Remove a completion provider.',
          'WTS-UnregisterProvider -Name <string>', '-Name  provider name',
          'WTS-UnregisterProvider -Name Mine',
          'Prefer WTS-SetProviderEnabled -Disable for the built-in providers.'),
        @('WTS-GetTerminalTheme', '', 'Read the active Windows Terminal color scheme, font and settings file path.',
          'WTS-GetTerminalTheme', '(none)',
          'WTS-GetTerminalTheme',
          'Used for the popup colors when useTerminalTheme is on. Returns nothing when the settings file is not found.'),
        @('WTS-ImportSettings', '', 'Reload the WTS settings from %APPDATA%\WTS\settings.json (and apply the terminal theme).',
          'WTS-ImportSettings', '(none)',
          'WTS-ImportSettings',
          'WTS also reloads the file by itself when it changes.'),
        @('WTS-SaveSettings', '', 'Save the current WTS settings to %APPDATA%\WTS\settings.json.',
          'WTS-SaveSettings', '(none)',
          'WTS-SaveSettings',
          'Only values that differ from the defaults are kept.')
    )
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($r in $rows) {
        $list.Add([pscustomobject]@{ Name = $r[0]; Alias = $r[1]; Synopsis = $r[2]; Usage = $r[3]; Parameters = $r[4]; Examples = $r[5]; Notes = $r[6] })
    }
    return $list.ToArray()
}

function Get-WTSHelpOptions {
    # Options of the WTS command line:  WTS <option>
    @(
        @('--update', 'Sync with GitHub: compares EVERY installed file (not only the version), reinstalls from scratch if anything differs, deletes files of old versions, then lists the updated (UPD), new (NEW) and deleted (DEL) files. Does nothing when all files are identical.'),
        @('--install', 'Install or reinstall WTS (the old folder is deleted first, leftovers of old versions are removed). Run from a file it uses the files next to the script, else GitHub.'),
        @('--uninstall', 'Remove WTS: module files and the profile block. Your settings are kept.'),
        @('--purge', 'With --uninstall: also delete the settings in %APPDATA%\WTS.'),
        @('--profile', 'Enable WTS in every PowerShell tab (adds a marked block with Import-Module WTS -DisableNameChecking to your profile). An existing WTS block is refreshed on every install/update even without this option.'),
        @('--ref', 'Use this GitHub branch, tag or commit, for example: --ref v1.0.1'),
        @('--force', 'Reinstall even when all files are already identical to GitHub.'),
        @('--quiet', 'Only show errors.'),
        @('--no-progress', 'Do not show the progress bar.'),
        @('--version', 'Show the installed and the online version (short: -V).'),
        @('--help', 'Show the help for all options (short: -h).')
    )
}

function Format-WTSHelpTip {
    param($Entry)
    $t = New-Object System.Collections.Generic.List[string]
    $t.Add([string]$Entry.Synopsis)
    $t.Add('')
    $t.Add('USAGE')
    $t.Add('  ' + $Entry.Usage)
    if ($Entry.Alias) { $t.Add(''); $t.Add('ALIAS'); $t.Add('  ' + $Entry.Alias) }
    $t.Add('')
    $t.Add('PARAMETERS')
    $t.Add('  ' + $Entry.Parameters)
    $t.Add('')
    $t.Add('EXAMPLES')
    foreach ($e in ([string]$Entry.Examples -split '~')) { $t.Add('  PS> ' + $e) }
    $t.Add('')
    $t.Add('NOTES')
    $t.Add('  ' + $Entry.Notes)
    $t.Add('')
    $t.Add('More: docs/MANUAL.md on https://github.com/osdenprog/WTS')
    return ($t.ToArray() -join "`n")
}

function Get-WTSWtsCompletions {
    [CmdletBinding()] param([string]$Line, [int]$Cursor)
    $out = @()
    if ($null -eq $Line -or $Cursor -lt 1 -or $Cursor -gt $Line.Length) { return $out }
    $seg = $Line.Substring(0, $Cursor)
    $cmp = [System.StringComparison]::OrdinalIgnoreCase

    # 1) options of the WTS command line:  WTS --u   /   WTS-Invoke -
    $m = [regex]::Match($seg, '(?i)(?:^|[|;&(])\s*(?:WTS|WTS-Invoke)\s+(\S*)$')
    if ($m.Success) {
        $word = $m.Groups[1].Value
        foreach ($o in (Get-WTSHelpOptions)) {
            if ($word.Length -eq 0 -or $o[0].StartsWith($word, $cmp) -or ($word -match '^-[A-Za-z]$' -and $o[0].StartsWith('--' + $word.Substring(1), $cmp))) {
                $out += [pscustomobject]@{
                    Display = $o[0]; InsertText = $o[0]; ReplacementIndex = ($seg.Length - $word.Length); ReplacementLength = $word.Length
                    Tooltip = ("WTS " + $o[0] + "`n`n" + $o[1] + "`n`nUSAGE`n  WTS " + $o[0] + "`n`nFull list: WTS --help"); Kind = 'Parameter'; Score = 1.5; Provider = 'WTSProvider'
                }
            }
        }
        return $out
    }

    # 2) WTS commands: the word at the start of a command (WTS, WTS-, WTS-St, or a part such as Status)
    $m = [regex]::Match($seg, '(?:^|[|;&(]|\{)\s*(\S*)$')
    if (-not $m.Success) { return $out }
    $word = $m.Groups[1].Value
    if ($word.Length -lt 2) { return $out }
    $start = $seg.Length - $word.Length
    foreach ($e in (Get-WTSHelpCatalog)) {
        $score = 0
        if ($e.Name.StartsWith($word, $cmp)) { $score = if ($word.Length -ge 3) { 1.5 } else { 0.8 } }
        elseif ($word.Length -ge 4 -and $e.Name.IndexOf($word, $cmp) -ge 0) { $score = 0.7 }
        if ($score -le 0) { continue }
        $display = $e.Name
        $out += [pscustomobject]@{
            Display = $display; InsertText = $e.Name; ReplacementIndex = $start; ReplacementLength = $word.Length
            Tooltip = (Format-WTSHelpTip $e); Kind = 'Command'; Score = $score; Provider = 'WTSProvider'
        }
    }
    # The short alias "WTS" itself
    if ('WTS'.StartsWith($word, $cmp) -and $word.Length -ge 2) {
        $e = (Get-WTSHelpCatalog) | Where-Object { $_.Name -eq 'WTS-Invoke' }
        $out += [pscustomobject]@{
            Display = 'WTS'; InsertText = 'WTS'; ReplacementIndex = $start; ReplacementLength = $word.Length
            Tooltip = ('Alias of WTS-Invoke' + "`n`n" + (Format-WTSHelpTip $e)); Kind = 'Command'; Score = 1.4; Provider = 'WTSProvider'
        }
    }
    return $out
}

[void](WTS-RegisterProvider -Name 'WTSProvider' -Enable -GetCompletions {
    param($line, $cursor)
    Get-WTSWtsCompletions -Line $line -Cursor $cursor
})
