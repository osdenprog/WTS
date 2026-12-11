# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Windows Terminal theme import
# Finds the Windows Terminal settings.json, resolves the color scheme of the
# profile this shell runs in ($env:WT_PROFILE_ID) and derives popup colors.
#------------------------------------------------------------------------------

# Schemes that ship inside Windows Terminal (not present in settings.json).
$script:WTBuiltinSchemes = @{
    'Campbell'            = @{ background = '#0C0C0C'; foreground = '#CCCCCC'; accent = '#3B78FF' }
    'Campbell Powershell' = @{ background = '#012456'; foreground = '#CCCCCC'; accent = '#3B78FF' }
    'One Half Dark'       = @{ background = '#282C34'; foreground = '#DCDFE4'; accent = '#61AFEF' }
    'One Half Light'      = @{ background = '#FAFAFA'; foreground = '#383A42'; accent = '#0184BC' }
    'Solarized Dark'      = @{ background = '#002B36'; foreground = '#839496'; accent = '#268BD2' }
    'Solarized Light'     = @{ background = '#FDF6E3'; foreground = '#657B83'; accent = '#268BD2' }
    'Vintage'             = @{ background = '#000000'; foreground = '#C0C0C0'; accent = '#0000FF' }
}

function ConvertTo-WTSRgb {
    param([string]$Hex)
    if (-not $Hex) { return $null }
    $h = $Hex.Trim().TrimStart('#')
    if ($h.Length -eq 3) { $h = ($h.ToCharArray() | ForEach-Object { "$_$_" }) -join '' }
    if ($h.Length -ge 6 -and $h -match '^[0-9a-fA-F]+$') {
        return @([Convert]::ToInt32($h.Substring(0, 2), 16), [Convert]::ToInt32($h.Substring(2, 2), 16), [Convert]::ToInt32($h.Substring(4, 2), 16))
    }
    return $null
}

function Merge-WTSColor {
    # Blend color A toward color B by T (0..1); returns #FFRRGGBB.
    param($A, $B, [double]$T)
    $r = for ($i = 0; $i -lt 3; $i++) { [int][Math]::Round($A[$i] + (($B[$i] - $A[$i]) * $T)) }
    '#FF{0:X2}{1:X2}{2:X2}' -f $r[0], $r[1], $r[2]
}

function ConvertFrom-WTJsonc {
    param([string]$Text)
    $keepStrings = [System.Text.RegularExpressions.MatchEvaluator]{ param($m) if ($m.Value.StartsWith('"')) { $m.Value } else { '' } }
    $clean = [regex]::Replace($Text, '"(?:\\.|[^"\\])*"|//[^\r\n]*|/\*[\s\S]*?\*/', $keepStrings)
    $clean = [regex]::Replace($clean, ',(\s*[}\]])', '$1')
    $clean | ConvertFrom-Json
}

function Get-WTTerminalSettingsPath {
    $la = $env:LOCALAPPDATA
    if (-not $la) { return $null }
    $cands = @(
        @{ Tag = 'WindowsTerminal_';        Path = "$la\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json" },
        @{ Tag = 'WindowsTerminalPreview_'; Path = "$la\Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json" },
        @{ Tag = 'WindowsTerminalCanary_';  Path = "$la\Packages\Microsoft.WindowsTerminalCanary_8wekyb3d8bbwe\LocalState\settings.json" },
        @{ Tag = '';                        Path = "$la\Microsoft\Windows Terminal\settings.json" }
    ) | Where-Object { Test-Path -LiteralPath $_.Path }
    if (-not $cands) { return $null }
    if (@($cands).Count -gt 1) {
        # Several installs: pick the one hosting this shell (walk up the process tree).
        try {
            $id = $PID
            for ($n = 0; $n -lt 8 -and $id; $n++) {
                $cim = Get-CimInstance Win32_Process -Filter "ProcessId=$id" -ErrorAction Stop
                if ($cim.Name -eq 'WindowsTerminal.exe' -and $cim.ExecutablePath) {
                    foreach ($c in $cands) {
                        if ($c.Tag -and $cim.ExecutablePath -like "*Microsoft.$($c.Tag)*") { return $c.Path }
                    }
                    break
                }
                $id = $cim.ParentProcessId
            }
        } catch { }
    }
    return @($cands)[0].Path
}

function WTS-GetTerminalTheme {
    [CmdletBinding()] param()
    $path = Get-WTTerminalSettingsPath
    if (-not $path) { return $null }
    try { $cfg = ConvertFrom-WTJsonc (Get-Content -LiteralPath $path -Raw -ErrorAction Stop) } catch { return $null }

    # Which profile is this shell in?
    $profilesNode = $cfg.profiles
    $list = if ($profilesNode.list) { @($profilesNode.list) } else { @($profilesNode) }
    $defaults = $profilesNode.defaults
    $wantId = ([string]$env:WT_PROFILE_ID).Trim('{}')
    $prof = $null
    if ($wantId) { $prof = $list | Where-Object { $_.guid -and ([string]$_.guid).Trim('{}') -ieq $wantId } | Select-Object -First 1 }

    $ref = $null
    if ($prof -and $prof.colorScheme) { $ref = $prof.colorScheme }
    elseif ($defaults -and $defaults.colorScheme) { $ref = $defaults.colorScheme }
    if (-not $ref) { $ref = 'Campbell' }

    # colorScheme can be a name or { dark, light }.
    $light = $false
    if ($cfg.theme -is [string] -and $cfg.theme -ieq 'light') { $light = $true }
    elseif ($cfg.theme -is [string] -and $cfg.theme -ieq 'dark') { $light = $false }
    else {
        try { $light = ((Get-ItemPropertyValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme) -eq 1) } catch { }
    }
    $name = if ($ref -is [string]) { $ref } elseif ($light -and $ref.light) { $ref.light } elseif ($ref.dark) { $ref.dark } else { 'Campbell' }

    $bg = $null; $fg = $null; $accent = $null
    $scheme = @($cfg.schemes) | Where-Object { $_ -and $_.name -ieq $name } | Select-Object -First 1
    if ($scheme) {
        $bg = $scheme.background; $fg = $scheme.foreground
        $accent = if ($scheme.brightBlue) { $scheme.brightBlue } elseif ($scheme.cyan) { $scheme.cyan } else { $scheme.blue }
    } else {
        $key = $script:WTBuiltinSchemes.Keys | Where-Object { $_ -ieq $name } | Select-Object -First 1
        $b = if ($key) { $script:WTBuiltinSchemes[$key] } else { $script:WTBuiltinSchemes['Campbell'] }
        $bg = $b.background; $fg = $b.foreground; $accent = $b.accent
    }
    $cBg = ConvertTo-WTSRgb $bg; $cFg = ConvertTo-WTSRgb $fg; $cAc = ConvertTo-WTSRgb $accent
    if (-not $cBg) { $cBg = @(12, 12, 12) }
    if (-not $cFg) { $cFg = @(204, 204, 204) }
    if (-not $cAc) { $cAc = @(59, 120, 255) }
    $black = @(0, 0, 0)

    # Font face of the profile (newer WT: font.face, older: fontFace).
    $face = $null
    foreach ($n in @($prof, $defaults)) {
        if ($n -and -not $face) {
            if ($n.font -and $n.font.face) { $face = [string]$n.font.face }
            elseif ($n.fontFace) { $face = [string]$n.fontFace }
        }
    }

    [pscustomobject]@{
        Path   = $path
        Scheme = $name
        FontFace = $face
        Colors = @{
            panelBackground        = (Merge-WTSColor $cBg $cFg 0.06)
            panelBorder            = (Merge-WTSColor $cBg $cFg 0.28)
            detailBackground       = (Merge-WTSColor $cBg $cFg 0.12)
            footerBackground       = (Merge-WTSColor $cBg $black 0.2)
            itemSelectedBackground = (Merge-WTSColor $cBg $cAc 0.4)
            text                   = (Merge-WTSColor $cFg $cFg 0)
            muted                  = (Merge-WTSColor $cBg $cFg 0.6)
            accent                 = (Merge-WTSColor $cAc $cAc 0)
            detailTitle            = (Merge-WTSColor $cAc $cAc 0)
            detailText             = (Merge-WTSColor $cBg $cFg 0.88)
        }
    }
}

function Get-WTSProfileName {
    # Name and GUID of the Windows Terminal profile this shell runs in (from WT_PROFILE_ID), or $null.
    $path = Get-WTTerminalSettingsPath
    if (-not $path) { return $null }
    $wantId = ([string]$env:WT_PROFILE_ID).Trim('{}')
    if (-not $wantId) { return $null }
    try { $cfg = ConvertFrom-WTJsonc (Get-Content -LiteralPath $path -Raw -ErrorAction Stop) } catch { return $null }
    $node = $cfg.profiles
    $list = if ($node.list) { @($node.list) } else { @($node) }
    $prof = $list | Where-Object { $_.guid -and ([string]$_.guid).Trim('{}') -ieq $wantId } | Select-Object -First 1
    if (-not $prof) { return $null }
    [pscustomobject]@{ Name = [string]$prof.name; Guid = $wantId }
}
