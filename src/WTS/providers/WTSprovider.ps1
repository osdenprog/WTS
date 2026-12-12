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

$script:WTSHelpCatalogCache = $null
$script:WTSHelpOptionsCache = $null
$script:WTSHelpNameBlob = $null

function Get-WTSHelpCatalog {
    if ($script:WTSHelpCatalogCache) { return $script:WTSHelpCatalogCache }
    # Name | Alias | Synopsis | Usage | Parameters | Examples | Notes     (lines separated with ~)
    $rows = @(
        @('WTS-Enable', '', 'Turn WTS on in the current Windows Terminal tab.',
          'WTS-Enable', '(none)',
          'WTS-Enable',
          'Needs PowerShell in Windows Terminal (ConsoleHost). Loads the settings, starts the popup and the background worker and registers the key handlers. Then just type; Ctrl+F switches fuzzy match on/off, Ctrl+H switches history on/off (the F and H buttons in the popup footer show the state, barred = off), Ctrl+Space = everything.'),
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
          'WTS [options]    or    WTS-Invoke [options]', '--update  --check  --install  --uninstall  --purge  --profile  --env  --no-env  --yes  --ref <name>  --force  --quiet  --no-progress  -V/--version  -h/--help',
          'WTS --update~WTS --check~WTS --env~WTS --update --yes~WTS --version~WTS --uninstall --purge',
          'Type  WTS  and a space to see all options in this popup. --check is a dry run: it lists what --update would change and changes nothing. After an install/update WTS also checks the optional extras (PSReadLine, Nerd Font, Windows Terminal theme, PowerShell 7) and asks Y/N before installing anything (--env asks again, --no-env skips, --yes answers Y). --update compares every file with GitHub (GitHub wins) and lists updated/new/deleted files; it also removes old leftovers (old module names, old Install.ps1) and refreshes the WTS block in your profile. Needs the copy of Install-WTS.ps1 kept in the WTS module folder.'),
        @('WTS-About', '', 'Open the About window: version, author and license.',
          'WTS-About', '(none)',
          'WTS-About',
          'The same window opens from the info button in the popup footer.'),
        @('WTS-Settings', '', 'Open the WTS settings window (font size, zoom, resizable popup, theme, icons, learning, fuzzy matching, providers, export/import ...).',
          'WTS-Settings', '(none)',
          'WTS-Settings',
          'The same window opens from the gear button in the popup footer. Settings are saved in %APPDATA%\WTS\settings.json.'),
        @('WTS-PopupTest', '', 'Show a sample popup for a few seconds to check that the window works.',
          'WTS-PopupTest [-Seconds <int>]', '-Seconds  how long to show the popup (default 5)',
          'WTS-PopupTest -Seconds 10',
          'If nothing appears, run WTS-Status and look at UiError.'),
        @('WTS-CompletionTest', '', 'Print the suggestions WTS would give for a line of text (no popup).',
          'WTS-CompletionTest [-Line <string>] [-All]', '-Line  the text to complete (default Get-Chi)   -All  also ask the on-request providers (fuzzy, history)',
          'WTS-CompletionTest -Line ''git ch''~WTS-CompletionTest -Line gcm -All',
          'Shows Display, Kind, replacement range and which provider produced each item.'),
        @('WTS-GetProvider', '', 'List the enabled completion providers with their mode (or one provider by name).',
          'WTS-GetProvider [-Name <string>]', '-Name  show this provider even when it is off',
          'WTS-GetProvider~WTS-GetProvider -Name FuzzyProvider',
          'Built in: PowerShellCommandProvider, WTSProvider, ToolProvider (git, npm, docker ...), SnippetProvider (auto); FuzzyProvider and HistoryProvider (manual at start = off until you switch them on with Ctrl+F / Ctrl+H or the F / H buttons); CmdCommandProvider (off). Modes: auto = every key press, manual = on request, off. The settings key "providers" decides the mode at start.'),
        @('WTS-SetProviderEnabled', '', 'Set the mode of a completion provider: auto (every key), manual (on request) or off.',
          'WTS-SetProviderEnabled -Name <string> [-Mode auto|manual|off] [-Enable] [-Disable]', '-Name  provider name   -Mode  auto, manual or off   -Enable  same as -Mode auto (default)   -Disable  same as -Mode off',
          'WTS-SetProviderEnabled -Name FuzzyProvider -Mode auto~WTS-SetProviderEnabled -Name CmdCommandProvider -Enable~WTS-SetProviderEnabled -Name HistoryProvider -Disable',
          'Applies to the current session only. To make it permanent set it under "providers" in settings.json ("auto", "manual", "off") or in the settings window. A provider that is slow several times in a row is switched to manual by WTS itself (see WTS-Perf).'),
        @('WTS-Perf', '', 'Show where the time of a suggestion goes: time per provider and stage, skipped key presses, cache hits.',
          'WTS-Perf [-Reset]', '-Reset  start counting again',
          'WTS-Perf~WTS-Perf -Reset',
          'Type a few words, then run WTS-Perf. Stage "key" is how long a key press kept the shell busy (aim: a few ms to about 30 ms). Providers that were switched to on-request because they were slow are listed in yellow.'),
        @('WTS-Refresh', '', 'Re-read aliases, command names, history and git refs in the background.',
          'WTS-Refresh', '(none)',
          'WTS-Refresh',
          'WTS does this by itself (command names once per tab, history and git refs when they change). Run it after installing a module or defining new functions/aliases so the fuzzy search knows them.'),
        @('WTS-RegisterProvider', '', 'Add your own completion provider (extension point).',
          'WTS-RegisterProvider -Name <string> -GetCompletions <scriptblock> [-Enable] [-Mode auto|manual|off] [-Context <scriptblock>] [-Exclusive] [-Tag <string>]', '-Name  unique name   -GetCompletions  scriptblock param($line,$cursor) returning items   -Enable  mode auto at once   -Mode  auto, manual (on request) or off   -Context  ask the provider only while this scriptblock returns true   -Tag  footer text while its context is active, for example (Ruby)   -Exclusive  while its context is true ask only such providers',
          'WTS-RegisterProvider -Name Mine -Enable -GetCompletions { param($line,$cursor) ... }',
          'Each item needs Display, InsertText, ReplacementIndex, ReplacementLength, Tooltip, Kind, Score, Provider. The Tooltip is shown in the description panel. Keep it fast: it runs inside the key press. Anything slow belongs in a background job (see docs/ARCHITECTURE.md).'),
        @('WTS-UnregisterProvider', '', 'Remove a completion provider.',
          'WTS-UnregisterProvider -Name <string>', '-Name  provider name',
          'WTS-UnregisterProvider -Name Mine',
          'Prefer WTS-SetProviderEnabled -Disable for the built-in providers.'),
        @('WTS-GetTerminalTheme', '', 'Read the active Windows Terminal color scheme, font and settings file path.',
          'WTS-GetTerminalTheme', '(none)',
          'WTS-GetTerminalTheme',
          'Used for the popup colors when useTerminalTheme is on. Returns nothing when the settings file is not found.'),
        @('WTS-ImportSettings', '', 'Reload the WTS settings from %APPDATA%\WTS\settings.json (and apply the terminal theme and the overrides).',
          'WTS-ImportSettings', '(none)',
          'WTS-ImportSettings',
          'WTS also reloads the file by itself when it changes. Overrides for the current Windows Terminal profile are applied here; folder overrides are applied when you change folder.'),
        @('WTS-SaveSettings', '', 'Save the current WTS settings to %APPDATA%\WTS\settings.json.',
          'WTS-SaveSettings', '(none)',
          'WTS-SaveSettings',
          'Writes the settings as WTS has read them (without the overrides applied for this tab).'),
        @('WTS-ExportSettings', '', 'Export your settings (and optionally what WTS learned) to a JSON file, for another computer.',
          'WTS-ExportSettings [-Path <file>] [-IncludeUsage]', '-Path  target file (default: Documents\WTS-settings-<date>.json)   -IncludeUsage  also export the learned usage counts',
          'WTS-ExportSettings~WTS-ExportSettings -Path D:\wts.json -IncludeUsage',
          'The settings window has the same function (Export... button). Import it with WTS-RestoreSettings.'),
        @('WTS-RestoreSettings', '', 'Restore settings from a file made by WTS-ExportSettings.',
          'WTS-RestoreSettings -Path <file>', '-Path  the exported JSON file',
          'WTS-RestoreSettings -Path D:\wts.json',
          'The current settings are kept as settings.json.bak first. The file is checked before anything is replaced. The settings window has an Import... button too.'),
        @('WTS-ClearUsage', '', 'Forget what WTS learned from your choices (the ranking by commands and folders).',
          'WTS-ClearUsage', '(none)',
          'WTS-ClearUsage',
          'Deletes %APPDATA%\WTS\usage.json. Set "learning": false in the settings to stop learning altogether.'),
        @('WTS-Alias', '', 'List the aliases of this session with the command each one stands for and its description.',
          'WTS-Alias [-Name <pattern>]', '-Name  alias name or wildcard (default *)',
          'WTS-Alias~WTS-Alias -Name g*',
          'In the popup an alias is shown as  ls -> Get-ChildItem  and its description panel describes the real command.')
    )
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($r in $rows) {
        $list.Add([pscustomobject]@{ Name = $r[0]; Alias = $r[1]; Synopsis = $r[2]; Usage = $r[3]; Parameters = $r[4]; Examples = $r[5]; Notes = $r[6] })
    }
    $script:WTSHelpCatalogCache = $list.ToArray()
    $script:WTSHelpNameBlob = ('|' + (($script:WTSHelpCatalogCache | ForEach-Object { $_.Name.ToLowerInvariant() }) -join '|') + '|')
    return $script:WTSHelpCatalogCache
}

function Get-WTSHelpOptions {
    if ($script:WTSHelpOptionsCache) { return $script:WTSHelpOptionsCache }
    # Options of the WTS command line:  WTS <option>
    $script:WTSHelpOptionsCache = @(
        @('--check', 'Dry run: shows what --update would change (UPD / NEW / DEL lists, profile block, leftovers of old versions) and the state of the optional extras, but changes nothing. Alias: --dry-run.'),
        @('--update', 'Sync with GitHub: compares EVERY installed file (not only the version), reinstalls from scratch if anything differs, deletes files of old versions, then lists the updated (UPD), new (NEW) and deleted (DEL) files. Does nothing when all files are identical.'),
        @('--install', 'Install or reinstall WTS (the old folder is deleted first, leftovers of old versions are removed). Run from a file it uses the files next to the script, else GitHub.'),
        @('--uninstall', 'Remove WTS: module files and the profile block. Your settings are kept.'),
        @('--purge', 'With --uninstall: also delete the settings in %APPDATA%\WTS.'),
        @('--profile', 'Enable WTS in every PowerShell tab (adds a marked block with Import-Module WTS -DisableNameChecking to your profile). An existing WTS block is refreshed on every install/update even without this option.'),
        @('--env', 'Check the optional extras - PSReadLine (2.2.6 or newer), a Nerd Font for the icons, Windows Terminal and its theme, PowerShell 7 - and offer to install or update what is missing. Asks [y/N]; N keeps WTS working with the minimum requirements. Alone it does only this check.'),
        @('--no-env', 'Skip the extras check after an install/update.'),
        @('--yes', 'Answer Y to every question of the extras check (short: -y).'),
        @('--ref', 'Use this GitHub branch, tag or commit, for example: --ref v1.0.3'),
        @('--force', 'Reinstall even when all files are already identical to GitHub.'),
        @('--quiet', 'Only show errors.'),
        @('--no-progress', 'Do not show the progress bar.'),
        @('--version', 'Show the installed and the online version (short: -V).'),
        @('--help', 'Show the help for all options (short: -h).')
    )
    return $script:WTSHelpOptionsCache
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
    # quick reject: almost every word typed has nothing to do with WTS
    [void](Get-WTSHelpCatalog)
    $lw = $word.ToLowerInvariant()
    if (-not ($lw.StartsWith('wts') -or 'wts'.StartsWith($lw) -or ($lw.Length -ge 4 -and $script:WTSHelpNameBlob.Contains($lw)))) { return $out }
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
