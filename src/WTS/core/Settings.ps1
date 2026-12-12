# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Settings (hashtable based, works on Windows PowerShell 5.1 and 7+)
# User settings live in %APPDATA%\WTS\settings.json (falls back to the
# module's config\settings.json). Keys are camelCase.
#------------------------------------------------------------------------------

function Get-WTSPalette {
    param([string]$Mode = 'dark')
    if ($Mode -ieq 'light') {
        return @{
            panelBackground = '#FFF3F3F3'; panelBorder = '#FFC8C8C8'; detailBackground = '#FFE8E8E8'
            footerBackground = '#FFE0E0E0'; itemSelectedBackground = '#FFCCE4F7'; text = '#FF1E1E1E'
            muted = '#FF666666'; accent = '#FF0066B8'; detailTitle = '#FF0066B8'; detailText = '#FF333333'
        }
    }
    @{
        panelBackground = '#FF1E1E1E'; panelBorder = '#FF454545'; detailBackground = '#FF252526'
        footerBackground = '#FF181818'; itemSelectedBackground = '#FF264F78'; text = '#FFE6E6E6'
        muted = '#FFAAAAAA'; accent = '#FF4FC1FF'; detailTitle = '#FF4FC1FF'; detailText = '#FFCCCCCC'
    }
}

function Get-WTSDefaultSettings {
    @{
        version          = 3
        enabled          = $true
        autoTrigger      = $true
        enterCompletes   = $false     # false: Enter runs the line as typed (Tab / double-click completes); true: Enter inserts the highlighted item first
        useTerminalTheme = $true
        popupTheme       = 'dark'
        minInputChars    = 1
        maxItems         = 12
        showDetailsPanel = $true
        icons            = 'auto'      # auto | nerd | letters
        onWindowMove     = 'follow'    # follow | hide
        fontFamily       = 'Cascadia Code, Consolas'
        fontSize         = 13
        resizable        = $false     # allow resizing the popup with the mouse (edges and corners)
        detailSplit      = 0          # list/description width ratio when resizable (0 = automatic)
        popupSize        = @{ width = 0; height = 0 }   # remembered size when resizable (0 = automatic)
        zoomOnWheel      = $true      # Ctrl + mouse wheel over the popup = zoom
        learning         = $true      # rank items you pick often higher (usage counts in %APPDATA%\WTS\usage.json)
        highlightMatch   = $true      # highlight the typed letters inside the suggestions
        providers        = @{         # per provider: "auto" (every key press), "manual" (off until switched on with Ctrl+F / Ctrl+H or the F / H footer buttons; Ctrl+Space includes it) or "off"; true/false also work
            PowerShellCommandProvider = 'auto'; WTSProvider = 'auto'; ToolProvider = 'auto'
            FuzzyProvider = 'manual'; HistoryProvider = 'manual'; SnippetProvider = 'auto'; CmdCommandProvider = 'off'
        }
        performance      = @{
            backgroundWorker = $true   # slow jobs (catalog, command names, history, git, parameter help) run in a background runspace
            skipWhileTyping  = $true   # no popup update while more keys are already waiting (typing bursts, slow computers)
            pastePause       = $true   # pasted text (Ctrl+V / right click): the popup stays hidden until the paste is finished, no suggestion per pasted character
            pasteGapMs       = 12      # two keys closer together than this (ms) are a paste, not typing
            pasteHoldMs      = 40      # the paste is over when no character arrived for this long (ms)
            cache            = $true   # narrow the previous result while you keep typing the same word
            slowProviderMs   = 60      # an automatic provider slower than this 4 times in a row is switched to on-request (0 = never)
        }
        snippets         = @{}        # name = text (or @{ text = '...'; description = '...' }): typing the name offers the text
        overrides        = @()        # per Windows Terminal profile / per folder settings, see docs\MANUAL.md
        colors = (Get-WTSPalette 'dark')
        keyBindings = @{ open = 'Ctrl+Spacebar'; fuzzy = 'Ctrl+f'; history = 'Ctrl+h' }   # open = all providers; fuzzy / history = switch that provider on/off for the tab ('' = no key)
        position = @{
            offsetX = 0; offsetY = 2; width = 620; maxHeight = 330
            chromeTop = 40; padding = 8
        }
    }
}

function Get-WTSUserSettingsPath {
    $dir = Join-Path $env:APPDATA 'WTS'
    Join-Path $dir 'settings.json'
}

function Get-WTSSettingsPath {
    $user = Get-WTSUserSettingsPath
    if (Test-Path -LiteralPath $user) { return $user }
    $mod = Join-Path $script:WTSModuleRoot 'config\settings.json'
    if (Test-Path -LiteralPath $mod) { return $mod }
    return $null
}

function Merge-WTSSettings {
    param($Target, $Source)
    if ($null -eq $Source) { return }
    foreach ($p in $Source.PSObject.Properties) {
        $name = $p.Name
        if ($name.StartsWith('$')) { continue }
        $key = $Target.Keys | Where-Object { $_ -ieq $name } | Select-Object -First 1
        if (-not $key) { continue }
        if ($Target[$key] -is [hashtable]) {
            if ($p.Value -is [System.Management.Automation.PSCustomObject]) { Merge-WTSSettings $Target[$key] $p.Value }
        } elseif ($null -ne $p.Value) {
            $Target[$key] = $p.Value
        }
    }
}

function ConvertTo-WTSHashtable {
    # PSCustomObject (from ConvertFrom-Json) -> hashtable, recursively (arrays are kept)
    param($Obj)
    if ($null -eq $Obj) { return @{} }
    if ($Obj -is [hashtable]) { return $Obj }
    $h = @{}
    foreach ($p in $Obj.PSObject.Properties) {
        if ($p.Value -is [System.Management.Automation.PSCustomObject]) { $h[$p.Name] = ConvertTo-WTSHashtable $p.Value }
        else { $h[$p.Name] = $p.Value }
    }
    return $h
}

function Copy-WTSHashtable {
    # Deep copy of nested hashtables (arrays and scalars are shared)
    param([hashtable]$H)
    $c = @{}
    foreach ($k in $H.Keys) {
        if ($H[$k] -is [hashtable]) { $c[$k] = Copy-WTSHashtable $H[$k] } else { $c[$k] = $H[$k] }
    }
    return $c
}

function Set-WTSProviderMap {
    # Applies the persistent provider modes (settings key "providers") to the registered providers.
    param([hashtable]$S)
    if (-not $S -or -not ($S.providers -is [hashtable])) { return }
    foreach ($k in @($S.providers.Keys)) {
        $p = $script:WTSProviders | Where-Object { $_.Name -eq $k } | Select-Object -First 1
        if ($p) { Set-WTSProviderMode $p (ConvertTo-WTSProviderMode $S.providers[$k]) }
    }
}

function Update-WTSFolderSettings {
    # Per-folder overrides ("overrides" entries with a "folder" pattern): re-evaluated when the current folder changes.
    # Only shell-side keys can differ per folder (enabled, autoTrigger, minInputChars, maxItems, learning, providers, ...).
    $rules = @($script:WTS.FolderRules)
    if ($rules.Count -eq 0 -or -not $script:WTS.BaseSettings) { return }
    $cwd = $script:WTS.Cwd
    if ($null -eq $cwd) { $cwd = ''; try { $cwd = (Get-Location).ProviderPath } catch { } }
    if ($cwd -eq $script:WTS.FolderCwd) { return }
    $script:WTS.FolderCwd = $cwd
    $eff = Copy-WTSHashtable $script:WTS.BaseSettings
    foreach ($r in $rules) {
        $pat = [Environment]::ExpandEnvironmentVariables([string]$r.folder)
        if (($cwd -like $pat) -or (($cwd.TrimEnd('\') + '\') -like $pat)) { Merge-WTSSettings $eff $r.settings }
    }
    $script:WTS.Settings = $eff
    Set-WTSProviderMap $eff
}

function WTS-ImportSettings {
    [CmdletBinding()] param()
    $s = Get-WTSDefaultSettings
    $path = Get-WTSSettingsPath
    try {
        if ($path) {
            $json = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ($json.popupTheme -ieq 'light') { $s.popupTheme = 'light'; $s.colors = Get-WTSPalette 'light' }
            Merge-WTSSettings $s $json
            # Files from before version 3 saved fuzzy / history as "true" (= every key press). Those two are on request now.
            $fv = 0
            try { $fv = [int]$json.version } catch { }
            if ($fv -lt 3) {
                foreach ($pn in @('FuzzyProvider', 'HistoryProvider')) { if ($s.providers[$pn] -is [bool] -and $s.providers[$pn]) { $s.providers[$pn] = 'manual' } }
                $s.version = 3
            }
            if ($json.PSObject.Properties['snippets'] -and $json.snippets) { $s.snippets = ConvertTo-WTSHashtable $json.snippets }
            if ($json.PSObject.Properties['overrides'] -and $json.overrides) { $s.overrides = @($json.overrides) }
            $script:WTS.SettingsStamp = (Get-Item -LiteralPath $path).LastWriteTimeUtc
            $script:WTS.SettingsPath = $path
        }
    } catch {
        Write-Warning "WTS: settings load failed, using defaults. $_"
    }
    $s.maxItems = [Math]::Max(1, [int]$s.maxItems)
    # Keep the user's own values (for the settings window / saving) before the theme overlay.
    # Persist only colors that differ from the palette of the chosen mode.
    $pal = Get-WTSPalette $s.popupTheme
    $over = @{}
    foreach ($k in $s.colors.Keys) { if ($s.colors[$k] -ne $pal[$k]) { $over[$k] = $s.colors[$k] } }
    $base = $s.Clone(); $base.colors = $over
    $script:WTS.BaseJson = $base | ConvertTo-Json -Depth 8

    # Overrides for this Windows Terminal profile are merged now; overrides with a "folder" are kept for Update-WTSFolderSettings.
    $script:WTS.FolderRules = @()
    $script:WTS.FolderCwd = $null
    $ov = @($s.overrides | Where-Object { $_ })
    if ($ov.Count -gt 0) {
        $baseTheme = [string]$s.popupTheme
        $pn = $null
        try { $pn = Get-WTSProfileName } catch { }
        foreach ($o in $ov) {
            if (-not $o.PSObject.Properties['settings'] -or -not $o.settings) { continue }
            if ($o.PSObject.Properties['profile']) {
                $pat = [string]$o.profile
                if (-not $pn -or -not (($pn.Name -like $pat) -or ($pn.Guid -like $pat))) { continue }
            }
            if ($o.PSObject.Properties['folder']) { $script:WTS.FolderRules += $o }
            else { Merge-WTSSettings $s $o.settings }
        }
        if ([string]$s.popupTheme -ine $baseTheme) { $s.colors = Get-WTSPalette ([string]$s.popupTheme) }
    }
    $script:WTS.WtPath = $null; $script:WTS.WtStamp = $null; $script:WTS.ThemeName = $null; $script:WTS.FontFace = $null
    if ($s.useTerminalTheme -or ([string]$s.icons -ne 'letters')) {
        try {
            $theme = WTS-GetTerminalTheme
            if ($theme) {
                if ($s.useTerminalTheme) {
                    foreach ($k in $theme.Colors.Keys) { $s.colors[$k] = $theme.Colors[$k] }
                    $script:WTS.ThemeName = $theme.Scheme
                }
                $script:WTS.FontFace = $theme.FontFace
                $script:WTS.WtPath = $theme.Path
                $script:WTS.WtStamp = (Get-Item -LiteralPath $theme.Path).LastWriteTimeUtc
            }
        } catch { Write-WTSLog "terminal theme: $_" }
    }
    $script:WTS.Settings = $s
    $script:WTS.BaseSettings = $s
    Set-WTSProviderMap $s
    return $s
}

function WTS-SaveSettings {
    [CmdletBinding()] param()
    try {
        $path = Get-WTSUserSettingsPath
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path) | Out-Null
        $out = $script:WTS.BaseJson | ConvertFrom-Json
        $out.version = 3
        $out | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $path -Encoding UTF8
        return $true
    } catch {
        Write-Warning "WTS: failed to save settings. $_"
        return $false
    }
}

function WTS-ExportSettings {
    <#
    .SYNOPSIS
    Exports your WTS settings (and optionally the learned usage counts) to a JSON file, for another computer.
    #>
    [CmdletBinding()] param([string]$Path, [switch]$IncludeUsage)
    if (-not $Path) { $Path = Join-Path ([Environment]::GetFolderPath('MyDocuments')) ('WTS-settings-{0}.json' -f (Get-Date -Format 'yyyyMMdd')) }
    if (-not $script:WTS.Settings) { [void](WTS-ImportSettings) }
    $obj = $script:WTS.BaseJson | ConvertFrom-Json
    $obj | Add-Member -NotePropertyName exportedBy -NotePropertyValue ('WTS ' + (Get-WTSModuleVersion)) -Force
    if ($IncludeUsage) {
        $u = Get-WTSUsagePath
        if (Test-Path -LiteralPath $u) {
            try { $obj | Add-Member -NotePropertyName usage -NotePropertyValue (Get-Content -LiteralPath $u -Raw | ConvertFrom-Json) -Force } catch { }
        }
    }
    [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent ([IO.Path]::GetFullPath($Path))))
    $obj | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $Path -Encoding UTF8
    Write-Host "WTS settings exported to $Path" -ForegroundColor Cyan
    return $Path
}

function WTS-RestoreSettings {
    <#
    .SYNOPSIS
    Restores WTS settings from a file made by WTS-ExportSettings (the current settings are kept as settings.json.bak).
    #>
    [CmdletBinding()] param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { Write-Warning "WTS: file not found: $Path"; return }
    try { $obj = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch { Write-Warning "WTS: $Path is not valid JSON ($($_.Exception.Message))."; return }
    $known = @((Get-WTSDefaultSettings).Keys)
    $hits = @($obj.PSObject.Properties | Where-Object { $known -contains $_.Name })
    if ($hits.Count -eq 0) { Write-Warning 'WTS: this file does not look like a WTS settings file.'; return }
    $dest = Get-WTSUserSettingsPath
    [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest))
    if (Test-Path -LiteralPath $dest) { Copy-Item -LiteralPath $dest -Destination ($dest + '.bak') -Force }
    if ($obj.PSObject.Properties['usage']) {
        try { $obj.usage | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Get-WTSUsagePath) -Encoding UTF8; $script:WTSUsage = $null } catch { }
        $obj.PSObject.Properties.Remove('usage')
    }
    if ($obj.PSObject.Properties['exportedBy']) { $obj.PSObject.Properties.Remove('exportedBy') }
    $obj | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $dest -Encoding UTF8
    [void](WTS-ImportSettings)
    Write-Host "WTS settings restored from $Path (previous settings: $dest.bak)" -ForegroundColor Cyan
}
