# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Overlay host (runs in the shell's runspace)
#
# WHY A SEPARATE THREAD: PSReadLine blocks the shell thread while waiting for
# keys, so a WPF window created there has no message pump and never paints.
# The popup therefore lives on its own STA runspace/thread that runs a WPF
# Dispatcher (see ui\UiThread.ps1). This file starts it and sends it commands.
#------------------------------------------------------------------------------

if (-not ('WTSNative' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class WTSNative {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [StructLayout(LayoutKind.Sequential)] public struct MONITORINFO { public int cbSize; public RECT rcMonitor; public RECT rcWork; public int dwFlags; }
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
  [DllImport("user32.dll")] public static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
  [DllImport("user32.dll")] public static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO mi);
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
}
"@
}

function Write-WTSLog {
    param([string]$Message)
    $script:WTS.LastLog = ("{0:HH:mm:ss} {1}" -f (Get-Date), $Message)     # shown by WTS-Status even without WTS_DEBUG
    if (-not $env:WTS_DEBUG) { return }
    try { Add-Content -LiteralPath (Join-Path $env:TEMP 'WTS.log') -Value ("{0:HH:mm:ss.fff} {1}" -f (Get-Date), $Message) } catch { }
}

#------------------------------------------------------------------------------
# UI thread lifecycle
#------------------------------------------------------------------------------
function Start-WTSUi {
    [CmdletBinding()] param()
    if ($script:WTS.Ui -and $script:WTS.Ui.Sync.Ready) { return $true }
    Stop-WTSUi

    $sync = [hashtable]::Synchronized(@{
        Ready = $false; Error = $null; ModuleRoot = $script:WTSModuleRoot
        Settings = $script:WTS.Settings
        BaseJson = $script:WTS.BaseJson
        Version = (Get-WTSModuleVersion)
        ClickIndex = -1
        Paused = [bool]$script:WTS.Paused
        WantFuzzy = $null; WantHistory = $null
        FontFace = $script:WTS.FontFace
        Palettes = @{ dark = (Get-WTSPalette 'dark'); light = (Get-WTSPalette 'light') }
        SettingsPath = (Get-WTSUserSettingsPath)
        TargetHwnd = [IntPtr]::Zero
    })
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = [System.Threading.ApartmentState]::STA
    $rs.ThreadOptions  = [System.Management.Automation.Runspaces.PSThreadOptions]::ReuseThread
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('sync', $sync)
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    $uiScript = Join-Path $script:WTSModuleRoot 'ui\UiThread.ps1'
    [void]$ps.AddScript("try { . '$uiScript' } catch { `$sync.Error = `$_.Exception.ToString() }", $false)
    $handle = $ps.BeginInvoke()
    $script:WTS.Ui = @{ Sync = $sync; Runspace = $rs; PowerShell = $ps; Handle = $handle }

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while (-not $sync.Ready -and -not $sync.Error -and $sw.ElapsedMilliseconds -lt 8000) { Start-Sleep -Milliseconds 25 }
    if (-not $sync.Ready) {
        Write-Warning "WTS: overlay UI failed to start. $($sync.Error)"
        Stop-WTSUi
        return $false
    }
    return $true
}

function Stop-WTSUi {
    $ui = $script:WTS.Ui
    if (-not $ui) { return }
    try {
        if ($ui.Sync.Dispatcher) { $ui.Sync.Dispatcher.InvokeShutdown() }
    } catch { }
    try { $ui.PowerShell.Stop() } catch { }
    try { $ui.PowerShell.Dispose() } catch { }
    try { $ui.Runspace.Close(); $ui.Runspace.Dispose() } catch { }
    $script:WTS.Ui = $null
    $script:WTS.Visible = $false
}

function Send-WTSUi {
    param([string]$Action, $Data = $null)
    $ui = $script:WTS.Ui
    if (-not ($ui -and $ui.Sync.Ready)) { return }
    try {
        $delegate = $ui.Sync[$Action]
        [void]$ui.Sync.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Send, [Delegate]$delegate, $Data)
    } catch { Write-WTSLog "Send-WTSUi($Action) failed: $_" }
}

#------------------------------------------------------------------------------
# Positioning: map the console cursor cell to screen coordinates.
# Windows Terminal exposes no cell metrics, so the terminal content area is
# estimated from the window client rect minus tab bar / padding (configurable).
#------------------------------------------------------------------------------
function Get-WTSAnchor {
    param([int]$ReplacementIndex, [int]$Cursor, [int]$ColDelta = 0)
    $hwnd = [WTSNative]::GetForegroundWindow()
    if ($hwnd -eq [IntPtr]::Zero) { return $null }
    $client = New-Object WTSNative+RECT
    if (-not [WTSNative]::GetClientRect($hwnd, [ref]$client)) { return $null }
    $origin = New-Object WTSNative+POINT
    [void][WTSNative]::ClientToScreen($hwnd, [ref]$origin)

    $f = 1.0
    try { $dpi = [WTSNative]::GetDpiForWindow($hwnd); if ($dpi -gt 0) { $f = $dpi / 96.0 } } catch { }
    $pos = $script:WTS.Settings.position
    $chrome = [double]$pos.chromeTop * $f
    $pad    = [double]$pos.padding * $f

    $raw  = $Host.UI.RawUI
    $wsz  = $raw.WindowSize
    $cpos = $raw.CursorPosition          # one console call each (they are slow under ConPTY)
    $cols = [Math]::Max(1, [int]$wsz.Width)
    $rows = [Math]::Max(1, [int]$wsz.Height)
    $cw = ($client.Right - $client.Left) - (2 * $pad)
    $ch = ($client.Bottom - $client.Top) - $chrome - $pad
    $cellW = $cw / $cols
    $cellH = $ch / $rows

    $cx = [int]$cpos.X + $ColDelta
    $cy = [int]$cpos.Y - [int]$raw.WindowPosition.Y
    $startCol = $cx - ($Cursor - $ReplacementIndex)
    if ($startCol -lt 0 -or $startCol -gt $cols) { $startCol = [Math]::Max(0, $cx) }

    $rowTop = $origin.Y + $chrome + ($cy * $cellH)
    @{
        X = [int]($origin.X + $pad + ($startCol * $cellW) + ([double]$pos.offsetX * $f))
        RowTop = [int]$rowTop
        RowBottom = [int]($rowTop + $cellH + ([double]$pos.offsetY * $f))
        Hwnd = $hwnd
    }
}

#------------------------------------------------------------------------------
# Public popup operations used by the engine
#------------------------------------------------------------------------------
function Show-WTSPopup {
    param($Items, [int]$Index = 0, $Anchor)
    if (-not $Anchor) { return }
    $ui = $script:WTS.Ui
    if (-not $ui) { if (-not (Start-WTSUi)) { return }; $ui = $script:WTS.Ui }
    $ui.Sync.TargetHwnd = $Anchor.Hwnd
    $rows = foreach ($it in $Items) {
        $mt = [int[]]@()
        if ($it.PSObject.Properties['Match'] -and $it.Match) { $mt = [int[]]@($it.Match) }
        [pscustomobject]@{ Display = [string]$it.Display; Kind = [string]$it.Kind; Tooltip = [string]$it.Tooltip; Match = $mt }
    }
    $tg = Get-WTSToggleState
    Send-WTSUi 'ActShow' ([pscustomobject]@{
        Items = @($rows); Index = $Index; X = $Anchor.X; RowTop = $Anchor.RowTop; RowBottom = $Anchor.RowBottom
        Hwnd = [int64]$Anchor.Hwnd
        ThemeOn = [bool]$script:WTS.Settings.useTerminalTheme
        Fuzzy = [bool]$tg.Fuzzy; History = [bool]$tg.History
        Lang = [string]$script:WTS.ActiveLang
    })
    $script:WTS.Visible = $true
}

function Hide-WTSPopup {
    if ($script:WTS.Visible) { Send-WTSUi 'ActHide' }
    $script:WTS.Visible = $false
}

function Select-WTSPopupIndex {
    param([int]$Index)
    Send-WTSUi 'ActSelect' $Index
}

function Get-WTSModuleVersion {
    try { [string](Import-PowerShellDataFile -LiteralPath (Join-Path $script:WTSModuleRoot 'WTS.psd1')).ModuleVersion } catch { '1.0.3' }
}

function WTS-About {
    [CmdletBinding()] param()
    if (-not $script:WTS.Ui) { if (-not (Start-WTSUi)) { return } }
    Send-WTSUi 'ActAbout'
}

function WTS-Settings {
    [CmdletBinding()] param()
    if (-not $script:WTS.Ui) { if (-not (Start-WTSUi)) { return } }
    Send-WTSUi 'ActSettings'
}
