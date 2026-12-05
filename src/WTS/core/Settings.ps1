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
        enabled          = $true
        autoTrigger      = $true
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
        colors = (Get-WTSPalette 'dark')
        keyBindings = @{ open = 'Ctrl+Spacebar' }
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

function WTS-ImportSettings {
    [CmdletBinding()] param()
    $s = Get-WTSDefaultSettings
    $path = Get-WTSSettingsPath
    try {
        if ($path) {
            $json = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ($json.popupTheme -ieq 'light') { $s.popupTheme = 'light'; $s.colors = Get-WTSPalette 'light' }
            Merge-WTSSettings $s $json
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
    $script:WTS.BaseJson = $base | ConvertTo-Json -Depth 6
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
    return $s
}

function WTS-SaveSettings {
    [CmdletBinding()] param()
    try {
        $path = Get-WTSUserSettingsPath
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path) | Out-Null
        $out = $script:WTS.BaseJson | ConvertFrom-Json
        $out.version = 2
        $out | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $path -Encoding UTF8
        return $true
    } catch {
        Write-Warning "WTS: failed to save settings. $_"
        return $false
    }
}
