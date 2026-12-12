# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - UI thread (runs in its own STA runspace, started by
# Start-WTSUi). Owns the WPF popup and runs a Dispatcher message loop.
# The shell thread drives it through the delegates stored in $sync (ActShow,
# ActHide, ActSelect, ActSettings). Pure view: all completion logic is in the
# shell runspace.
#------------------------------------------------------------------------------
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Add-Type -AssemblyName System.Windows.Forms
# A double-click in the popup presses Tab in the terminal (Tab completes with the highlighted item). The key is sent with the
# Win32 call keybd_event (own tiny type WTSKeys, compiled while the popup thread is idle after start-up): it needs no message loop and
# does not wait for the terminal. SendKeys.Send did nothing here (no key arrived), SendWait froze the popup: both only as fallback.
function global:Initialize-WTSKeys {
    try {
        if ('WTSKeys' -as [type]) { return $true }
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class WTSKeys {
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    public static void Tap(byte vk, byte scan) { keybd_event(vk, scan, 0, UIntPtr.Zero); keybd_event(vk, scan, 2, UIntPtr.Zero); }
}
'@
        return [bool]('WTSKeys' -as [type])
    } catch { return $false }
}
function global:Write-WTSUiLog {
    param([string]$Message)
    try { Add-Content -LiteralPath (Join-Path $env:TEMP 'WTS.log') -Value ('{0:HH:mm:ss.fff} ui {1}' -f (Get-Date), $Message) -Encoding UTF8 } catch { }
}
function global:Send-WTSTabKey {
    $how = 'none'
    try { if (Initialize-WTSKeys) { [WTSKeys]::Tap(9, 15); $how = 'keybd_event' } } catch { }
    if ($how -eq 'none') { try { [System.Windows.Forms.SendKeys]::SendWait('{TAB}'); $how = 'SendWait' } catch { } }
    if ($env:WTS_DEBUG) { Write-WTSUiLog ('tab key sent with ' + $how) }
}
. (Join-Path $sync.ModuleRoot 'ui\SettingsWindow.ps1')
. (Join-Path $sync.ModuleRoot 'ui\AboutWindow.ps1')

$s = $sync.Settings
$c = $s.colors
$global:wtasConv = New-Object System.Windows.Media.BrushConverter
function global:ConvertTo-WTSBrush { param([string]$Hex) $global:wtasConv.ConvertFromString($Hex) }
$global:wtasBrushText   = ConvertTo-WTSBrush $c.text
$global:wtasBrushAccent = ConvertTo-WTSBrush $c.accent

function global:Get-WTSGlyph {
    param([string]$Kind)
    switch ($Kind) {
        'Command' { 'C' } 'Parameter' { 'P' } 'Value' { 'V' } 'Variable' { '$' } 'File' { 'F' }
        'Folder' { 'D' } 'History' { 'H' } 'Method' { 'M' } 'Property' { 'p' } 'Type' { 'T' }
        'Keyword' { 'K' } 'Alias' { 'A' } 'Snippet' { 'S' } 'Branch' { 'B' } default { '.' }
    }
}

# --- Icons: Nerd Font glyphs when the terminal font is a Nerd Font (or forced), else letters ---------
$nerdRx = '(?i)nerd|\bNF[MP]?\b|caskaydia|meslolgs|symbols'
$iconMode = [string]$s.icons
$termFace = [string]$sync.FontFace
$isNerd = [bool]($termFace -and ($termFace -match $nerdRx))
$iconFont = $null
if ($iconMode -eq 'nerd' -or ($iconMode -eq 'auto' -and $isNerd)) {
    if ($isNerd) { $iconFont = $termFace }
    else {
        try {
            $iconFont = [System.Windows.Media.Fonts]::SystemFontFamilies | ForEach-Object { $_.Source } |
                Where-Object { $_ -match 'Nerd Font|\bNF\b' } | Select-Object -First 1
        } catch { }
        if (-not $iconFont) { $iconFont = 'Symbols Nerd Font Mono' }
    }
}
$global:wtasUseIcons = [bool]$iconFont
if ($iconFont) { $global:wtasIconFont = New-Object System.Windows.Media.FontFamily("$iconFont, Segoe UI Symbol") }
$global:wtasOnMove = [string]$s.onWindowMove
$global:wtasRef = $null

function global:Get-WTSNerdIcon {
    param([string]$Kind, [string]$Name)
    $cp = 0xF15B                                   # generic file
    switch ($Kind) {
        'Folder'    { $cp = 0xF07B }
        'Command'   { $cp = 0xF120 }
        'Parameter' { $cp = 0xF292 }
        'Variable'  { $cp = 0xF121 }
        'History'   { $cp = 0xF1DA }
        'Method'    { $cp = 0xF0AD }
        'Property'  { $cp = 0xF02B }
        'Type'      { $cp = 0xF1B2 }
        'Keyword'   { $cp = 0xF084 }
        'Value'     { $cp = 0xF111 }
        'Alias'     { $cp = 0xF0C1 }
        'Snippet'   { $cp = 0xF0C5 }
        'Branch'    { $cp = 0xE725 }
        'File' {
            $ext = ''
            try { $ext = [IO.Path]::GetExtension($Name.Trim().Trim([char]34, [char]39)).ToLowerInvariant() } catch { }
            switch -regex ($ext) {
                '^\.(ps1|psm1|psd1|sh|bash|zsh|bat|cmd)$'                                   { $cp = 0xF489 }
                '^\.(py|js|ts|jsx|tsx|cs|go|rs|c|cpp|h|hpp|java|json|xml|yml|yaml|html|htm|css|scss|sql|php|rb|lua|kt|swift|vb)$' { $cp = 0xF1C9 }
                '^\.(png|jpg|jpeg|gif|bmp|svg|ico|webp)$'                                   { $cp = 0xF1C5 }
                '^\.(zip|7z|rar|tar|gz|tgz|bz2|xz)$'                                        { $cp = 0xF1C6 }
                '^\.pdf$'                                                                   { $cp = 0xF1C1 }
                '^\.(doc|docx)$'                                                            { $cp = 0xF1C2 }
                '^\.(xls|xlsx|csv)$'                                                        { $cp = 0xF1C3 }
                '^\.(ppt|pptx)$'                                                            { $cp = 0xF1C4 }
                '^\.(mp3|wav|flac|ogg|m4a)$'                                                { $cp = 0xF1C7 }
                '^\.(mp4|mkv|avi|mov|wmv|webm)$'                                            { $cp = 0xF1C8 }
                '^\.(txt|md|log|rtf)$'                                                      { $cp = 0xF15C }
                '^\.(exe|msi|dll)$'                                                         { $cp = 0xF17A }
                '^\.(ini|cfg|conf|toml|env)$'                                               { $cp = 0xF013 }
                '^\.lnk$'                                                                   { $cp = 0xF0C1 }
            }
        }
    }
    [string][char]$cp
}

$showDetails = [bool]$s.showDetailsPanel
$width = [int]$s.position.width
if (-not $showDetails) { $width = [int]($width * 0.62) }
$lbMax = [Math]::Max(80, [int]$s.position.maxHeight - 32)
# Everything in the popup scales with the font size (13 = the design size).
$fs = [double]$s.fontSize
if ($fs -lt 8 -or $fs -gt 32) { $fs = 13 }
$zf = $fs / 13.0
$global:wtasFs = $fs
$global:wtasZoom = $zf
$global:wtasBaseWidth = $width
$global:wtasBaseLb = $lbMax
$width = [int][Math]::Round($width * $zf)
$lbMax = [int][Math]::Round($lbMax * $zf)
$hintSize = [Math]::Round([Math]::Max(8, $fs * 0.8), 1)
$gripVis = if ($s.resizable) { 'Visible' } else { 'Collapsed' }
$splitVis = if ($s.resizable -and $showDetails) { 'Visible' } else { 'Collapsed' }
$detMin = if ($showDetails) { 80 } else { 0 }
$global:wtasShowDetails = $showDetails
$detailVis = if ($showDetails) { 'Visible' } else { 'Collapsed' }
$detailCol = if ($showDetails) { '0.85*' } else { '0' }
$gear = [string][char]0x2699
$ico = [int][Math]::Round($fs * 1.35)
$mutedHex = [string]$c.muted
$modeKey = if ($s.popupTheme -ieq 'light') { 'light' } else { 'dark' }
$global:wtasMode = $modeKey
$global:wtasSun = [string][char]0x2600
$global:wtasMoon = [string][char]0x263E
$modeVis = if ($s.useTerminalTheme) { 'Collapsed' } else { 'Visible' }
$modeGlyph = if ($modeKey -eq 'light') { $global:wtasSun } else { $global:wtasMoon }

$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
 Width="$width" SizeToContent="Height" WindowStyle="None" ResizeMode="NoResize"
 ShowInTaskbar="False" Topmost="True" ShowActivated="False" Focusable="False"
 AllowsTransparency="True" Background="Transparent"
 FontFamily="$($s.fontFamily)" FontSize="$fs">
 <Window.Resources>
  <SolidColorBrush x:Key="SelBrush" Color="$($c.itemSelectedBackground)"/>
  <Style TargetType="ListBoxItem">
   <Setter Property="Focusable" Value="False"/>
   <Setter Property="Template">
    <Setter.Value>
     <ControlTemplate TargetType="ListBoxItem">
      <Border x:Name="Bd" Background="Transparent" Padding="6,3" CornerRadius="3">
       <ContentPresenter/>
      </Border>
      <ControlTemplate.Triggers>
       <Trigger Property="IsSelected" Value="True">
        <Setter TargetName="Bd" Property="Background" Value="{DynamicResource SelBrush}"/>
       </Trigger>
      </ControlTemplate.Triggers>
     </ControlTemplate>
    </Setter.Value>
   </Setter>
  </Style>
 </Window.Resources>
 <Border x:Name="RootBorder" Background="$($c.panelBackground)" BorderBrush="$($c.panelBorder)" BorderThickness="1" CornerRadius="6" ClipToBounds="True">
  <Grid>
   <Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
   <Grid x:Name="Body" Grid.Row="0">
    <Grid.ColumnDefinitions><ColumnDefinition Width="*" MinWidth="80"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="$detailCol" MinWidth="$detMin"/></Grid.ColumnDefinitions>
    <ListBox x:Name="Items" Grid.Column="0" Background="Transparent" Foreground="$($c.text)" BorderThickness="0"
     Padding="4" Focusable="False" MaxHeight="$lbMax"
     ScrollViewer.VerticalScrollBarVisibility="Hidden" ScrollViewer.HorizontalScrollBarVisibility="Disabled"/>
    <GridSplitter x:Name="Splitter" Grid.Column="1" Width="6" HorizontalAlignment="Center" VerticalAlignment="Stretch"
     ResizeDirection="Columns" ResizeBehavior="PreviousAndNext" ShowsPreview="False" Background="#01000000" Cursor="SizeWE"
     Visibility="$splitVis" ToolTip="Drag to resize the list and the description; double-click to reset"/>
    <Border x:Name="DetailPanel" Grid.Column="2" Background="$($c.detailBackground)" Padding="10,8" Visibility="$detailVis" MaxHeight="$lbMax" ClipToBounds="True">
     <Grid>
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
      <TextBlock x:Name="DetailTitle" Grid.Row="0" Foreground="$($c.detailTitle)" FontWeight="SemiBold" TextWrapping="Wrap" Margin="0,0,0,6"/>
      <TextBox x:Name="Detail" Grid.Row="1" IsReadOnly="True" IsReadOnlyCaretVisible="False" BorderThickness="0" Padding="0"
       Background="Transparent" Foreground="$($c.detailText)" FontFamily="$($s.fontFamily)" FontSize="$fs" TextWrapping="Wrap"
       VerticalScrollBarVisibility="Hidden" HorizontalScrollBarVisibility="Disabled" ContextMenu="{x:Null}"
       SelectionBrush="Transparent" SelectionOpacity="0"
       ToolTip="Wheel scrolls. Drag to select text; right-click copies the selection (or everything)."/>
      <Canvas x:Name="SelCanvas" Grid.Row="1" IsHitTestVisible="False" ClipToBounds="True"/>
     </Grid>
    </Border>
   </Grid>
   <Border x:Name="FooterBorder" Grid.Row="1" Background="$($c.footerBackground)" Padding="8,2" MinHeight="24">
    <DockPanel>
     <Border x:Name="TogGroup" DockPanel.Dock="Left" CornerRadius="4" Background="#18808080" Padding="2,0" Margin="0,0,12,0" VerticalAlignment="Center">
      <StackPanel Orientation="Horizontal">
       <Button x:Name="FBtn" MinWidth="20" MinHeight="20" Padding="2,0" Background="Transparent" BorderThickness="0" Cursor="Hand"
        ToolTip="Fuzzy match: click or press Ctrl+F to switch on / off">
        <Viewbox x:Name="FIcon" Width="$ico" Height="$ico"><Canvas Width="16" Height="16">
         <TextBlock x:Name="FTxt" Text="F" Canvas.Left="3.6" Canvas.Top="0.4" FontSize="13" FontWeight="Bold" FontFamily="Segoe UI" Foreground="$mutedHex" Opacity="0.6"/>
         <Line x:Name="FX" X1="2" Y1="14.5" X2="14" Y2="1.5" Stroke="$mutedHex" StrokeThickness="1.7"/>
        </Canvas></Viewbox>
       </Button>
       <Button x:Name="HBtn" MinWidth="20" MinHeight="20" Padding="2,0" Background="Transparent" BorderThickness="0" Cursor="Hand"
        ToolTip="History: click or press Ctrl+H to switch on / off">
        <Viewbox x:Name="HIcon" Width="$ico" Height="$ico"><Canvas Width="16" Height="16">
         <TextBlock x:Name="HTxt" Text="H" Canvas.Left="2.8" Canvas.Top="0.4" FontSize="13" FontWeight="Bold" FontFamily="Segoe UI" Foreground="$mutedHex" Opacity="0.6"/>
         <Line x:Name="HX" X1="2" Y1="14.5" X2="14" Y2="1.5" Stroke="$mutedHex" StrokeThickness="1.7"/>
        </Canvas></Viewbox>
       </Button>
      </StackPanel>
     </Border>
     <TextBlock x:Name="LangTag" DockPanel.Dock="Left" Text="" Visibility="Collapsed" FontWeight="Bold" FontSize="$hintSize" Foreground="$($c.accent)" VerticalAlignment="Center" Margin="0,0,10,0"
      ToolTip="Language provider active here: only this language is suggested"/>
     <Button x:Name="Gear" Content="$gear" DockPanel.Dock="Right" MinWidth="22" MinHeight="20" Padding="2,0" FontSize="$fs"
      Foreground="$($c.muted)" Background="Transparent" BorderThickness="0" Cursor="Hand" ToolTip="Settings"/>
     <Button x:Name="ModeBtn" Content="$modeGlyph" DockPanel.Dock="Right" MinWidth="22" MinHeight="20" Padding="2,0" FontSize="$fs"
      FontFamily="Segoe UI Symbol" Foreground="$($c.muted)" Background="Transparent" BorderThickness="0" Cursor="Hand"
      Visibility="$modeVis" ToolTip="Switch dark / light popup"/>
     <Button x:Name="AboutBtn" DockPanel.Dock="Right" MinWidth="22" MinHeight="20" Padding="2,0"
      Background="Transparent" BorderThickness="0" Cursor="Hand" ToolTip="About WTS: version, author, license">
      <Viewbox x:Name="AboutIcon" Width="$ico" Height="$ico"><Canvas Width="16" Height="16">
       <Ellipse x:Name="AboutC" Width="14" Height="14" Canvas.Left="1" Canvas.Top="1" Stroke="$mutedHex" StrokeThickness="1.3"/>
       <TextBlock x:Name="AboutI" Text="i" Canvas.Left="6.6" Canvas.Top="0.6" FontSize="12" FontWeight="Bold" FontFamily="Segoe UI" Foreground="$mutedHex"/>
      </Canvas></Viewbox>
     </Button>
     <Button x:Name="HelpBtn" DockPanel.Dock="Right" MinWidth="22" MinHeight="20" Padding="2,0"
      Background="Transparent" BorderThickness="0" Cursor="Hand" ToolTip="Help: open the manual on GitHub">
      <Viewbox x:Name="HelpIcon" Width="$ico" Height="$ico"><Canvas Width="16" Height="16">
       <Ellipse x:Name="HelpC" Width="14" Height="14" Canvas.Left="1" Canvas.Top="1" Stroke="$mutedHex" StrokeThickness="1.3"/>
       <TextBlock x:Name="HelpQ" Text="?" Canvas.Left="5.2" Canvas.Top="0.6" FontSize="12" FontWeight="Bold" FontFamily="Segoe UI" Foreground="$mutedHex"/>
      </Canvas></Viewbox>
     </Button>
     <Button x:Name="ToggleBtn" DockPanel.Dock="Right" MinWidth="22" MinHeight="20" Padding="2,0"
      Background="Transparent" BorderThickness="0" Cursor="Hand" ToolTip="Suggestions on: click to pause while typing">
      <Viewbox x:Name="EyeIcon" Width="$ico" Height="$ico"><Canvas Width="16" Height="16">
       <Path x:Name="EyeP" Data="M1,8 Q8,0.5 15,8 Q8,15.5 1,8 Z" Stroke="$mutedHex" StrokeThickness="1.3" Fill="Transparent"/>
       <Ellipse x:Name="EyeD" Width="4.6" Height="4.6" Canvas.Left="5.7" Canvas.Top="5.7" Fill="$mutedHex"/>
       <Line x:Name="EyeX" X1="2" Y1="14.5" X2="14" Y2="1.5" Stroke="$mutedHex" StrokeThickness="1.7" Visibility="Collapsed"/>
      </Canvas></Viewbox>
     </Button>
     <TextBlock x:Name="Hint" Text="Up/Down   Tab / double-click insert   Enter run   Esc close   Ctrl+Space open" Foreground="$($c.muted)" FontSize="$hintSize" VerticalAlignment="Center"/>
    </DockPanel>
   </Border>
   <Grid x:Name="Grips" Grid.Row="0" Grid.RowSpan="2" Visibility="$gripVis">
    <Border x:Name="GripL" Tag="L" HorizontalAlignment="Left" VerticalAlignment="Stretch" Width="5" Margin="0,9" Background="#01000000" Cursor="SizeWE"/>
    <Border x:Name="GripR" Tag="R" HorizontalAlignment="Right" VerticalAlignment="Stretch" Width="5" Margin="0,9" Background="#01000000" Cursor="SizeWE"/>
    <Border x:Name="GripT" Tag="T" VerticalAlignment="Top" HorizontalAlignment="Stretch" Height="5" Margin="9,0" Background="#01000000" Cursor="SizeNS"/>
    <Border x:Name="GripB" Tag="B" VerticalAlignment="Bottom" HorizontalAlignment="Stretch" Height="5" Margin="9,0" Background="#01000000" Cursor="SizeNS"/>
    <Border x:Name="GripTL" Tag="TL" HorizontalAlignment="Left" VerticalAlignment="Top" Width="9" Height="9" Background="#01000000" Cursor="SizeNWSE"/>
    <Border x:Name="GripTR" Tag="TR" HorizontalAlignment="Right" VerticalAlignment="Top" Width="9" Height="9" Background="#01000000" Cursor="SizeNESW"/>
    <Border x:Name="GripBL" Tag="BL" HorizontalAlignment="Left" VerticalAlignment="Bottom" Width="9" Height="9" Background="#01000000" Cursor="SizeNESW"/>
    <Border x:Name="GripBR" Tag="BR" HorizontalAlignment="Right" VerticalAlignment="Bottom" Width="9" Height="9" Background="#01000000" Cursor="SizeNWSE"/>
   </Grid>
  </Grid>
 </Border>
</Window>
"@

$global:wtasWin = [System.Windows.Markup.XamlReader]::Parse($xaml)
$global:wtasList = $global:wtasWin.FindName('Items')
$global:wtasDetail = $global:wtasWin.FindName('Detail')
$global:wtasDetailTitle = $global:wtasWin.FindName('DetailTitle')

# Create the HWND now and make it non-activating (never steals focus from the
# terminal). Do NOT add WS_EX_TRANSPARENT: the gear button must stay clickable.
$helper = New-Object System.Windows.Interop.WindowInteropHelper($global:wtasWin)
$global:wtasHwnd = $helper.EnsureHandle()
$ex = [WTSNative]::GetWindowLong($global:wtasHwnd, -20)
[void][WTSNative]::SetWindowLong($global:wtasHwnd, -20, ($ex -bor 0x80 -bor 0x08000000))  # TOOLWINDOW | NOACTIVATE

function global:Update-WTSDetail {
    $sel = $global:wtasList.SelectedItem
    if (-not $sel) { return }
    $t = $sel.Tag
    $global:wtasDetailTitle.Text = "$($t.Kind)  -  $($t.Display)"
    $tip = [string]$t.Tooltip
    if ($tip.Length -gt 20000) { $tip = $tip.Substring(0, 20000) + '...' }
    $global:wtasDetail.Text = $tip
    $global:wtasDetail.ScrollToHome()
}

$global:wtasWin.FindName('Gear').Add_Click({ Show-WTSSettingsUi })
$global:wtasWin.FindName('AboutBtn').Add_Click({ Show-WTSAboutUi })
$global:wtasWin.FindName('HelpBtn').Add_Click({
    try { Start-Process 'https://github.com/osdenprog/WTS/blob/main/docs/MANUAL.md' } catch { }
})

# Eye button (like the VS Code terminal suggest toggle): pause / resume suggestions while typing.
# Paused = no automatic popup; Ctrl+Space still opens it. The shell side reads $sync.Paused.
function global:Set-WTSEyeState {
    try {
        $w = $global:wtasWin
        $paused = [bool]$sync.Paused
        $w.FindName('EyeX').Visibility = if ($paused) { 'Visible' } else { 'Collapsed' }
        $w.FindName('EyeD').Opacity = if ($paused) { 0.45 } else { 1.0 }
        $w.FindName('ToggleBtn').ToolTip = if ($paused) { 'Suggestions paused: click to turn them on (Ctrl+Space still opens this popup)' } else { 'Suggestions on: click to pause while typing' }
    } catch { }
}
$global:wtasWin.FindName('ToggleBtn').Add_Click({
    $sync.Paused = -not [bool]$sync.Paused
    Set-WTSEyeState
})
Set-WTSEyeState

# F / H buttons (left group of the footer): fuzzy match and history on/off. The click only records the wish in
# $sync.WantFuzzy / WantHistory; the shell side applies it (Sync-WTSToggleRequests) at the next key or refresh.
$global:wtasTog = @{ F = $false; H = $false }
function global:Set-WTSToggleState {
    try {
        $w = $global:wtasWin
        $acc = $global:wtasBrushAccent
        $mut = $global:wtasBrushMuted
        if (-not $mut) { $mut = $global:wtasBrushText }
        $names = @{ F = 'Fuzzy match'; H = 'History' }
        $keys = @{ F = 'Ctrl+F'; H = 'Ctrl+H' }
        foreach ($n in 'F', 'H') {
            $on = [bool]$global:wtasTog[$n]
            $b = if ($on) { $acc } else { $mut }
            $t = $w.FindName($n + 'Txt'); $x = $w.FindName($n + 'X')
            $t.Foreground = $b; $x.Stroke = $b
            $t.Opacity = if ($on) { 1.0 } else { 0.6 }
            $x.Visibility = if ($on) { 'Collapsed' } else { 'Visible' }
            $w.FindName($n + 'Btn').ToolTip = if ($on) { $names[$n] + ' is ON (asked on every key): click or press ' + $keys[$n] + ' to switch it off' } else { $names[$n] + ' is OFF: click or press ' + $keys[$n] + ' to switch it on (Ctrl+Space still includes it)' }
        }
    } catch { }
}
$global:wtasWin.FindName('FBtn').Add_Click({
    $global:wtasTog['F'] = -not [bool]$global:wtasTog['F']
    $sync.WantFuzzy = [bool]$global:wtasTog['F']
    Set-WTSToggleState
})
$global:wtasWin.FindName('HBtn').Add_Click({
    $global:wtasTog['H'] = -not [bool]$global:wtasTog['H']
    $sync.WantHistory = [bool]$global:wtasTog['H']
    Set-WTSToggleState
})

# Language tag in the footer, between brackets: (Python), (C#) ... shown while a language provider is active.
function global:Set-WTSLangTag {
    param([string]$Tag)
    try {
        $t = $global:wtasWin.FindName('LangTag')
        $t.Text = $Tag
        $t.Visibility = if ($Tag) { 'Visible' } else { 'Collapsed' }
        $t.Foreground = if ($global:wtasBrushAccent) { $global:wtasBrushAccent } else { $t.Foreground }
    } catch { }
}

function global:Set-WTSMode {
    param([string]$Mode)
    $p = $sync.Palettes[$Mode]
    if (-not $p) { return }
    $w = $global:wtasWin
    $global:wtasMode = $Mode
    $w.Resources['SelBrush'] = ConvertTo-WTSBrush $p.itemSelectedBackground
    $root = $w.FindName('RootBorder')
    $root.Background = ConvertTo-WTSBrush $p.panelBackground
    $root.BorderBrush = ConvertTo-WTSBrush $p.panelBorder
    $w.FindName('DetailPanel').Background = ConvertTo-WTSBrush $p.detailBackground
    $w.FindName('FooterBorder').Background = ConvertTo-WTSBrush $p.footerBackground
    $w.FindName('Hint').Foreground = ConvertTo-WTSBrush $p.muted
    $w.FindName('Gear').Foreground = ConvertTo-WTSBrush $p.muted
    $mutedBrush = ConvertTo-WTSBrush $p.muted
    foreach ($n in 'AboutC', 'HelpC', 'EyeP', 'EyeX') { $w.FindName($n).Stroke = $mutedBrush }
    foreach ($n in 'AboutI', 'HelpQ') { $w.FindName($n).Foreground = $mutedBrush }
    $w.FindName('EyeD').Fill = $mutedBrush
    $mb = $w.FindName('ModeBtn')
    $mb.Foreground = ConvertTo-WTSBrush $p.muted
    $mb.Content = if ($Mode -eq 'light') { $global:wtasSun } else { $global:wtasMoon }
    $global:wtasDetailTitle.Foreground = ConvertTo-WTSBrush $p.detailTitle
    $global:wtasDetail.Foreground = ConvertTo-WTSBrush $p.detailText
    $global:wtasSelBrush = New-WTSSelBrush $p.accent
    Update-WTSSelectionOverlay
    $global:wtasList.Foreground = ConvertTo-WTSBrush $p.text
    $global:wtasBrushText = ConvertTo-WTSBrush $p.text
    $global:wtasBrushAccent = ConvertTo-WTSBrush $p.accent
    $global:wtasBrushMuted = $mutedBrush
    Set-WTSToggleState
    try { $w.FindName('LangTag').Foreground = $global:wtasBrushAccent } catch { }
    foreach ($lbi in $global:wtasList.Items) {
        $sp = $lbi.Content
        $sp.Children[0].Foreground = $global:wtasBrushAccent
        $sp.Children[1].Foreground = $global:wtasBrushText
    }
}

function global:Save-WTSPopupSetting {
    param([string]$Name, $Value)
    try {
        $obj = $sync.BaseJson | ConvertFrom-Json
        $obj | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force
        $sync.BaseJson = $obj | ConvertTo-Json -Depth 6
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $sync.SettingsPath) | Out-Null
        $sync.BaseJson | Set-Content -LiteralPath $sync.SettingsPath -Encoding UTF8
        $sync.Settings[$Name] = $Value
    } catch { $sync.Error = "Save $Name failed: $($_.Exception.Message)" }
}

# Zoom: resize the whole popup (list, details, footer, width) from one font size.
function global:Set-WTSZoom {
    param([double]$Size)
    $Size = [Math]::Min(32, [Math]::Max(8, $Size))
    $w = $global:wtasWin
    $z = $Size / 13.0
    $global:wtasFs = $Size
    $global:wtasZoom = $z
    $w.FontSize = $Size
    if (-not $global:wtasManual) {
        $w.Width = [Math]::Round($global:wtasBaseWidth * $z)
        $lb = [Math]::Round($global:wtasBaseLb * $z)
        $global:wtasList.MaxHeight = $lb
        $w.FindName('DetailPanel').MaxHeight = $lb
    }
    $w.FindName('Hint').FontSize = [Math]::Round([Math]::Max(8, $Size * 0.8), 1)
    foreach ($n in 'Gear', 'ModeBtn', 'Detail') { $w.FindName($n).FontSize = $Size }
    $w.FindName('LangTag').FontSize = [Math]::Round([Math]::Max(8, $Size * 0.8), 1)
    $icoSize = [Math]::Round($Size * 1.35)
    foreach ($n in 'AboutIcon', 'HelpIcon', 'EyeIcon', 'FIcon', 'HIcon') { $w.FindName($n).Width = $icoSize; $w.FindName($n).Height = $icoSize }
    $baseW = if ($global:wtasUseIcons) { 24 } else { 18 }
    foreach ($lbi in $global:wtasList.Items) { $lbi.Content.Children[0].Width = [Math]::Round($baseW * $z) }
    $w.UpdateLayout()
    Update-WTSSelectionOverlay
    # Keep the popup attached to the cursor line (it grows downward, or upward when shown above the line).
    $a = $global:wtasAnchor
    if ($a -and $w.IsVisible) {
        $r = New-Object WTSNative+RECT
        [void][WTSNative]::GetWindowRect($global:wtasHwnd, [ref]$r)
        $pw = $r.Right - $r.Left; $ph = $r.Bottom - $r.Top
        $y = if ($a.Above) { $a.RowTop - $ph - 2 } else { $a.RowBottom }
        if (-not $a.Above -and ($y + $ph -gt $a.WorkBottom)) { $y = $a.RowTop - $ph - 2; $a.Above = $true }
        if ($y -lt $a.WorkTop) { $y = $a.WorkTop }
        $x = $a.X
        if ($x + $pw -gt $a.WorkRight) { $x = $a.WorkRight - $pw }
        if ($x -lt $a.WorkLeft) { $x = $a.WorkLeft }
        [void][WTSNative]::SetWindowPos($global:wtasHwnd, [IntPtr](-1), [int]$x, [int]$y, 0, 0, 0x0001 -bor 0x0010 -bor 0x0040)
        $a.X = $x
        if ($global:wtasRef) { $global:wtasRef.X = [int]$x; $global:wtasRef.Y = [int]$y }
    }
}

function global:Get-WTSScrollViewer {
    param($Element)
    if ($Element -is [System.Windows.Controls.ScrollViewer]) { return $Element }
    $n = [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($Element)
    for ($i = 0; $i -lt $n; $i++) {
        $r = Get-WTSScrollViewer ([System.Windows.Media.VisualTreeHelper]::GetChild($Element, $i))
        if ($r) { return $r }
    }
    return $null
}

# --- Popup size: automatic, or a user size (resizable option) kept in settings 'popupSize' --------------
$global:wtasManual = $false
function global:Set-WTSPopupSize {
    $w = $global:wtasWin
    $ps = $sync.Settings.popupSize
    $manual = [bool]($sync.Settings.resizable -and $ps -and [int]$ps.width -gt 0 -and [int]$ps.height -gt 0)
    $global:wtasManual = $manual
    $w.FindName('Grips').Visibility = if ($sync.Settings.resizable) { 'Visible' } else { 'Collapsed' }
    $w.FindName('Splitter').Visibility = if ($sync.Settings.resizable -and $global:wtasShowDetails) { 'Visible' } else { 'Collapsed' }
    if ($global:wtasShowDetails) {
        $cols = $w.FindName('Body').ColumnDefinitions
        $r = 0.0
        try { $r = [double]$sync.Settings.detailSplit } catch { }
        if ($sync.Settings.resizable -and $r -gt 0.15 -and $r -lt 0.85) {
            $cols[0].Width = New-Object System.Windows.GridLength($r, [System.Windows.GridUnitType]::Star)
            $cols[2].Width = New-Object System.Windows.GridLength((1.0 - $r), [System.Windows.GridUnitType]::Star)
        } else {
            $cols[0].Width = New-Object System.Windows.GridLength(1.0, [System.Windows.GridUnitType]::Star)
            $cols[2].Width = New-Object System.Windows.GridLength(0.85, [System.Windows.GridUnitType]::Star)
        }
    }
    if ($manual) {
        $w.SizeToContent = 'Manual'
        $w.Width = [double]$ps.width; $w.Height = [double]$ps.height
        $global:wtasList.MaxHeight = [double]::PositiveInfinity
        $w.FindName('DetailPanel').MaxHeight = [double]::PositiveInfinity
    } else {
        $w.SizeToContent = 'Height'
        $z = $global:wtasZoom
        $w.Width = [Math]::Round($global:wtasBaseWidth * $z)
        $lb = [Math]::Round($global:wtasBaseLb * $z)
        $global:wtasList.MaxHeight = $lb
        $w.FindName('DetailPanel').MaxHeight = $lb
    }
}

# Splitter between the list and the description (resizable option): remember the ratio.
$global:wtasWin.FindName('Splitter').Add_DragCompleted({
    try {
        $cols = $global:wtasWin.FindName('Body').ColumnDefinitions
        $a = $cols[0].ActualWidth; $d = $cols[2].ActualWidth
        if (($a + $d) -gt 0) { Save-WTSPopupSetting 'detailSplit' ([Math]::Round($a / ($a + $d), 3)) }
    } catch { }
})
$global:wtasWin.FindName('Splitter').Add_MouseDoubleClick({
    try { Save-WTSPopupSetting 'detailSplit' 0; Set-WTSPopupSize } catch { }
})

$global:wtasRs = $null
foreach ($gn in 'GripL', 'GripR', 'GripT', 'GripB', 'GripTL', 'GripTR', 'GripBL', 'GripBR') {
    $g = $global:wtasWin.FindName($gn)
    $g.Add_PreviewMouseLeftButtonDown({
        param($sender, $e)
        try {
            $w = $global:wtasWin
            if ($e.ClickCount -ge 2) {            # double-click an edge: back to automatic size
                Save-WTSPopupSetting 'popupSize' @{ width = 0; height = 0 }
                Set-WTSPopupSize
                $e.Handled = $true; return
            }
            $w.SizeToContent = 'Manual'
            $w.Width = $w.ActualWidth; $w.Height = $w.ActualHeight
            $global:wtasList.MaxHeight = [double]::PositiveInfinity
            $w.FindName('DetailPanel').MaxHeight = [double]::PositiveInfinity
            $r = New-Object WTSNative+RECT
            [void][WTSNative]::GetWindowRect($global:wtasHwnd, [ref]$r)
            $p = [System.Windows.Forms.Cursor]::Position
            $global:wtasRs = @{ Edge = [string]$sender.Tag; L = $r.Left; T = $r.Top; R = $r.Right; B = $r.Bottom; PX = $p.X; PY = $p.Y }
            [void]$sender.CaptureMouse()
            $e.Handled = $true
        } catch { }
    })
    $g.Add_PreviewMouseMove({
        param($sender, $e)
        try {
            $rs = $global:wtasRs
            if (-not $rs -or -not $sender.IsMouseCaptured) { return }
            $p = [System.Windows.Forms.Cursor]::Position
            $dx = $p.X - $rs.PX; $dy = $p.Y - $rs.PY
            $L = $rs.L; $T = $rs.T; $R = $rs.R; $B = $rs.B
            $edge = $rs.Edge
            if ($edge.Contains('L')) { $L += $dx }
            if ($edge.Contains('R')) { $R += $dx }
            if ($edge.Contains('T')) { $T += $dy }
            if ($edge.Contains('B')) { $B += $dy }
            $minW = 260; $minH = 110
            if ($R - $L -lt $minW) { if ($edge.Contains('L')) { $L = $R - $minW } else { $R = $L + $minW } }
            if ($B - $T -lt $minH) { if ($edge.Contains('T')) { $T = $B - $minH } else { $B = $T + $minH } }
            # HWND_TOPMOST; SWP_NOACTIVATE | SWP_SHOWWINDOW
            [void][WTSNative]::SetWindowPos($global:wtasHwnd, [IntPtr](-1), [int]$L, [int]$T, [int]($R - $L), [int]($B - $T), 0x0010 -bor 0x0040)
            $rs.CL = $L; $rs.CT = $T
            $e.Handled = $true
        } catch { }
    })
    $g.Add_PreviewMouseLeftButtonUp({
        param($sender, $e)
        try {
            $sender.ReleaseMouseCapture()
            $rs = $global:wtasRs
            $global:wtasRs = $null
            if (-not $rs -or $null -eq $rs.CL) { return }
            $w = $global:wtasWin
            $wd = [int][Math]::Round($w.ActualWidth); $ht = [int][Math]::Round($w.ActualHeight)
            $w.Width = $wd; $w.Height = $ht
            $global:wtasManual = $true
            if ($global:wtasRef) { $global:wtasRef.X = [int]$rs.CL; $global:wtasRef.Y = [int]$rs.CT }
            if ($global:wtasAnchor) { $global:wtasAnchor.X = [int]$rs.CL }
            Save-WTSPopupSetting 'popupSize' @{ width = $wd; height = $ht }
            $e.Handled = $true
        } catch { }
    })
}

# Click an item in the list to select it (the description follows); double-click inserts it.
$global:wtasLastClick = @{ T = 0L; I = -1 }
$global:wtasList.Add_PreviewMouseLeftButtonDown({
    param($sender, $e)
    try {
        # Which item is under the mouse: a hit test returns a real visual (the OriginalSource can be a Run of the highlighted text,
        # which is not a visual: clicks on the letters of an item were ignored before).
        $o = $null
        try { $hit = [System.Windows.Media.VisualTreeHelper]::HitTest($sender, $e.GetPosition($sender)); if ($hit) { $o = $hit.VisualHit } } catch { }
        if (-not $o) { $o = $e.OriginalSource }
        while ($o -and -not ($o -is [System.Windows.Controls.ListBoxItem])) {
            if ($o -is [System.Windows.Media.Visual]) { $o = [System.Windows.Media.VisualTreeHelper]::GetParent($o) }
            elseif ($o -is [System.Windows.ContentElement]) { $o = [System.Windows.LogicalTreeHelper]::GetParent($o) }
            else { $o = $null }
        }
        if (-not $o) { if ($env:WTS_DEBUG) { Write-WTSUiLog 'click: no item under the mouse' }; return }
        $sw0 = [System.Diagnostics.Stopwatch]::StartNew()
        $sender.SelectedItem = $o
        $idx = [int]$sender.SelectedIndex
        $sync.ClickIndex = $idx
        # double-click = two clicks on the same item within the system double-click time (WPF also asks for the same pixel area: too strict)
        $now = [Environment]::TickCount64
        $lc = $global:wtasLastClick
        $dbl = ($e.ClickCount -ge 2) -or ($lc.I -eq $idx -and ($now - $lc.T) -le 500)
        if ($dbl) { $global:wtasLastClick = @{ T = 0L; I = -1 } } else { $global:wtasLastClick = @{ T = $now; I = $idx } }
        if ($dbl) { Send-WTSTabKey }
        else {
            # the highlight is drawn first; the description follows right after (a click must feel instant)
            [void]$global:wtasWin.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Normal, [Action]{ try { Update-WTSDetail } catch { } })
        }
        $e.Handled = $true
        if ($env:WTS_DEBUG) {
            $fg = $false; try { $fg = ([WTSNative]::GetForegroundWindow() -eq $sync.TargetHwnd) } catch { }
            Write-WTSUiLog ('click x{0} item {1} double={2} terminalForeground={3}: {4} ms' -f $e.ClickCount, $idx, $dbl, $fg, $sw0.ElapsedMilliseconds)
        }
    } catch { if ($env:WTS_DEBUG) { Write-WTSUiLog ('click error: ' + $_) } }
})

# Text selection in the description: done by hand because the popup never takes keyboard focus.
# WPF does not paint the selection of an unfocused text box reliably, so the highlight is drawn on
# a canvas over the text (one rectangle per visible line).
$global:wtasSelCanvas = $global:wtasWin.FindName('SelCanvas')
function global:New-WTSSelBrush {
    param([string]$Hex)
    $b = $global:wtasConv.ConvertFromString($Hex).Clone()
    $b.Opacity = 0.45
    $b
}
$global:wtasSelBrush = New-WTSSelBrush $c.accent
function global:Update-WTSSelectionOverlay {
    try {
        $tb = $global:wtasDetail; $cv = $global:wtasSelCanvas
        $cv.Children.Clear()
        if ($tb.SelectionLength -le 0) { return }
        $txt = [string]$tb.Text
        $s0 = $tb.SelectionStart; $e0 = $s0 + $tb.SelectionLength
        $first = $tb.GetFirstVisibleLineIndex(); $last = $tb.GetLastVisibleLineIndex()
        if ($first -lt 0 -or $last -lt $first) { return }
        for ($ln = $first; $ln -le $last; $ln++) {
            $ls = $tb.GetCharacterIndexFromLineIndex($ln)
            $ll = $tb.GetLineLength($ln)
            $a = [Math]::Max($s0, $ls); $b = [Math]::Min($e0, $ls + $ll)
            while ($b -gt $a -and ($txt[$b - 1] -eq [char]13 -or $txt[$b - 1] -eq [char]10)) { $b-- }
            if ($b -le $a) { continue }
            $r1 = $tb.GetRectFromCharacterIndex($a, $false)
            $r2 = $tb.GetRectFromCharacterIndex($b - 1, $true)
            if ($r1.IsEmpty -or $r2.IsEmpty) { continue }
            $rect = New-Object System.Windows.Shapes.Rectangle
            $rect.Width = [Math]::Max(2, [Math]::Max($r2.Left, $r2.Right) - $r1.Left)
            $rect.Height = $r1.Height
            $rect.Fill = $global:wtasSelBrush
            [System.Windows.Controls.Canvas]::SetLeft($rect, $r1.Left)
            [System.Windows.Controls.Canvas]::SetTop($rect, $r1.Top)
            [void]$cv.Children.Add($rect)
        }
    } catch { }
}
$global:wtasDetail.Add_SelectionChanged({ Update-WTSSelectionOverlay })
$global:wtasDetail.Add_SizeChanged({ Update-WTSSelectionOverlay })
$global:wtasDetail.AddHandler([System.Windows.Controls.ScrollViewer]::ScrollChangedEvent,
    [System.Windows.Controls.ScrollChangedEventHandler]{ param($sender, $e) Update-WTSSelectionOverlay })
$global:wtasSelAnchor = -1
$global:wtasDetail.Add_PreviewMouseLeftButtonDown({
    param($sender, $e)
    try {
        $txt = [string]$sender.Text
        if ($txt.Length -eq 0) { return }
        $idx = $sender.GetCharacterIndexFromPoint($e.GetPosition($sender), $true)
        if ($idx -lt 0) { $idx = 0 }
        if ($idx -ge $txt.Length) { $idx = $txt.Length - 1 }
        if ($e.ClickCount -ge 3) { $sender.SelectAll() }
        elseif ($e.ClickCount -eq 2) {
            $a = $idx; $b = $idx
            while ($a -gt 0 -and $txt[$a - 1] -match '\S') { $a-- }
            while ($b -lt $txt.Length -and $txt[$b] -match '\S') { $b++ }
            $sender.Select($a, $b - $a)
        } else {
            $global:wtasSelAnchor = $idx
            $sender.Select($idx, 0)
            [void]$sender.CaptureMouse()
        }
        $e.Handled = $true
    } catch { }
})
$global:wtasDetail.Add_PreviewMouseMove({
    param($sender, $e)
    try {
        if (-not $sender.IsMouseCaptured -or $global:wtasSelAnchor -lt 0 -or $e.LeftButton -ne 'Pressed') { return }
        $len = $sender.Text.Length
        if ($len -eq 0) { return }
        $idx = $sender.GetCharacterIndexFromPoint($e.GetPosition($sender), $true)
        if ($idx -lt 0) { return }
        $a = $global:wtasSelAnchor
        if ($idx -ge $a) { $sender.Select($a, [Math]::Min($len, $idx + 1) - $a) } else { $sender.Select($idx, $a - $idx) }
    } catch { }
})
$global:wtasDetail.Add_PreviewMouseLeftButtonUp({
    param($sender, $e)
    try { $sender.ReleaseMouseCapture(); $global:wtasSelAnchor = -1 } catch { }
})

# Right-click on the description copies the selected text (or all of it). The keyboard stays in the
# terminal, so Ctrl+C cannot be used inside the popup.
$global:wtasHintText = $null
$global:wtasCopyTimer = New-Object System.Windows.Threading.DispatcherTimer
$global:wtasCopyTimer.Interval = [TimeSpan]::FromMilliseconds(1300)
$global:wtasCopyTimer.Add_Tick({
    $global:wtasCopyTimer.Stop()
    if ($null -ne $global:wtasHintText) { $global:wtasWin.FindName('Hint').Text = $global:wtasHintText; $global:wtasHintText = $null }
})
$global:wtasDetail.Add_PreviewMouseRightButtonUp({
    param($sender, $e)
    try {
        $txt = if ($sender.SelectedText.Length -gt 0) { $sender.SelectedText } else { $sender.Text }
        if ($txt.Length -gt 0) {
            try { [System.Windows.Clipboard]::SetText($txt) } catch { [System.Windows.Clipboard]::SetDataObject($txt, $true) }
            $hint = $global:wtasWin.FindName('Hint')
            if ($null -eq $global:wtasHintText) { $global:wtasHintText = $hint.Text }
            $hint.Text = 'Copied to clipboard'
            $global:wtasCopyTimer.Stop(); $global:wtasCopyTimer.Start()
        }
        $e.Handled = $true
    } catch { }
})

# Hold Ctrl and scroll the mouse wheel over the popup to zoom (option zoomOnWheel).
$global:wtasZoomTimer = New-Object System.Windows.Threading.DispatcherTimer
$global:wtasZoomTimer.Interval = [TimeSpan]::FromMilliseconds(700)
$global:wtasZoomTimer.Add_Tick({
    $global:wtasZoomTimer.Stop()
    Save-WTSPopupSetting 'fontSize' $global:wtasFs
})
$global:wtasWin.Add_PreviewMouseWheel({
    param($sender, $e)
    try {
        $ctrl = (([int][System.Windows.Input.Keyboard]::Modifiers) -band 2) -ne 0
        if ($ctrl) {
            if (-not $sync.Settings.zoomOnWheel) { return }
            $step = if ($e.Delta -gt 0) { 1 } else { -1 }
            Set-WTSZoom ($global:wtasFs + $step)
            $e.Handled = $true
            $global:wtasZoomTimer.Stop(); $global:wtasZoomTimer.Start()
            return
        }
        # Plain wheel over the suggestion list: scroll it (selection stays with the keyboard).
        # Over the description the wheel scrolls the text box by itself.
        $lst = $global:wtasList
        $pt = $e.GetPosition($lst)
        if ($pt.X -ge 0 -and $pt.Y -ge 0 -and $pt.X -le $lst.ActualWidth -and $pt.Y -le $lst.ActualHeight) {
            $sv = $global:wtasListSv
            if (-not $sv) { $sv = Get-WTSScrollViewer $lst; $global:wtasListSv = $sv }      # found once, not on every wheel step
            if ($sv) {
                for ($i = 0; $i -lt 2; $i++) { if ($e.Delta -gt 0) { $sv.LineUp() } else { $sv.LineDown() } }
                $e.Handled = $true
            }
        }
    } catch { }
})

function global:Save-WTSPopupTheme {
    param([string]$Mode)
    try {
        $obj = $sync.BaseJson | ConvertFrom-Json
        $obj.popupTheme = $Mode
        $sync.BaseJson = $obj | ConvertTo-Json -Depth 6
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $sync.SettingsPath) | Out-Null
        $sync.BaseJson | Set-Content -LiteralPath $sync.SettingsPath -Encoding UTF8
    } catch { $sync.Error = "Save theme failed: $($_.Exception.Message)" }
}

$global:wtasWin.FindName('ModeBtn').Add_Click({
    $new = if ($global:wtasMode -eq 'light') { 'dark' } else { 'light' }
    Set-WTSMode $new
    Save-WTSPopupTheme $new
})

$sync.ActShow = [Action[object]]{
    param($d)
    try {
        $list = $global:wtasList
        $list.Items.Clear()
        foreach ($it in $d.Items) {
            $k = New-Object System.Windows.Controls.TextBlock
            if ($global:wtasUseIcons) {
                $k.Text = (Get-WTSNerdIcon $it.Kind $it.Display); $k.FontFamily = $global:wtasIconFont; $k.Width = [Math]::Round(24 * $global:wtasZoom)
            } else {
                $k.Text = (Get-WTSGlyph $it.Kind); $k.Width = [Math]::Round(18 * $global:wtasZoom); $k.FontWeight = 'Bold'
            }
            $k.Foreground = $global:wtasBrushAccent
            $t = New-Object System.Windows.Controls.TextBlock
            $t.Foreground = $global:wtasBrushText
            $mt = @()
            try { if ($it.Match) { $mt = @($it.Match) } } catch { }
            if ($mt.Count -gt 0) {
                # the letters you typed are drawn in the accent colour and bold
                $dtext = [string]$it.Display
                $hit = New-Object 'System.Collections.Generic.HashSet[int]'
                foreach ($mi2 in $mt) { [void]$hit.Add([int]$mi2) }
                $pos = 0
                while ($pos -lt $dtext.Length) {
                    $on = $hit.Contains($pos)
                    $end = $pos
                    while ($end -lt $dtext.Length -and ($hit.Contains($end) -eq $on)) { $end++ }
                    $run = New-Object System.Windows.Documents.Run($dtext.Substring($pos, $end - $pos))
                    if ($on) { $run.Foreground = $global:wtasBrushAccent; $run.FontWeight = 'Bold' }
                    [void]$t.Inlines.Add($run)
                    $pos = $end
                }
            } else { $t.Text = $it.Display }
            $sp = New-Object System.Windows.Controls.StackPanel
            $sp.Orientation = 'Horizontal'
            [void]$sp.Children.Add($k); [void]$sp.Children.Add($t)
            $lbi = New-Object System.Windows.Controls.ListBoxItem
            $lbi.Content = $sp; $lbi.Tag = $it
            [void]$list.Items.Add($lbi)
        }
        if ($list.Items.Count -eq 0) { $global:wtasWin.Hide(); $sync.Hidden = $true; return }
        $sync.ClickIndex = -1
        Set-WTSPopupSize
        Set-WTSEyeState
        $global:wtasTog['F'] = [bool]$d.Fuzzy; $global:wtasTog['H'] = [bool]$d.History
        Set-WTSToggleState
        Set-WTSLangTag ([string]$d.Lang)
        $global:wtasWin.FindName('ModeBtn').Visibility = if ($d.ThemeOn) { 'Collapsed' } else { 'Visible' }
        $list.SelectedIndex = [Math]::Min([Math]::Max(0, [int]$d.Index), $list.Items.Count - 1)
        $list.ScrollIntoView($list.SelectedItem)
        Update-WTSDetail

        $win = $global:wtasWin; $hwnd = $global:wtasHwnd
        if (-not $win.IsVisible) { $win.Left = -32000; $win.Top = -32000; $win.Show() }
        $win.UpdateLayout()
        $r = New-Object WTSNative+RECT
        [void][WTSNative]::GetWindowRect($hwnd, [ref]$r)
        $w = $r.Right - $r.Left; $h = $r.Bottom - $r.Top

        $mon = [WTSNative]::MonitorFromWindow([IntPtr][int64]$d.Hwnd, 2)
        $mi = New-Object WTSNative+MONITORINFO
        $mi.cbSize = [System.Runtime.InteropServices.Marshal]::SizeOf([type][WTSNative+MONITORINFO])
        [void][WTSNative]::GetMonitorInfo($mon, [ref]$mi)
        $x = [int]$d.X; $y = [int]$d.RowBottom
        if ($x + $w -gt $mi.rcWork.Right) { $x = $mi.rcWork.Right - $w }
        if ($x -lt $mi.rcWork.Left) { $x = $mi.rcWork.Left }
        $above = $false
        if ($y + $h -gt $mi.rcWork.Bottom) { $y = [int]$d.RowTop - $h - 2; $above = $true }
        if ($y -lt $mi.rcWork.Top) { $y = $mi.rcWork.Top }
        # HWND_TOPMOST(-1); SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW
        [void][WTSNative]::SetWindowPos($hwnd, [IntPtr](-1), $x, $y, 0, 0, 0x0001 -bor 0x0010 -bor 0x0040)
        $global:wtasAnchor = @{ Above = $above; RowTop = [int]$d.RowTop; RowBottom = [int]$d.RowBottom; X = $x
            WorkTop = $mi.rcWork.Top; WorkBottom = $mi.rcWork.Bottom; WorkLeft = $mi.rcWork.Left; WorkRight = $mi.rcWork.Right }
        $tr = New-Object WTSNative+RECT
        if ([WTSNative]::GetWindowRect([IntPtr][int64]$d.Hwnd, [ref]$tr)) {
            $global:wtasRef = @{ L = $tr.Left; T = $tr.Top; W = ($tr.Right - $tr.Left); H = ($tr.Bottom - $tr.Top); X = $x; Y = $y }
        }
        $sync.Hidden = $false
    } catch {
        $sync.Error = "Show failed: $($_.Exception.Message)"
    }
}
$sync.ActHide = [Action[object]]{ param($d) $global:wtasWin.Hide(); $sync.Hidden = $true; $global:wtasRef = $null }
$sync.ActSelect = [Action[object]]{
    param($i)
    $list = $global:wtasList
    if ($list.Items.Count -gt 0) {
        $list.SelectedIndex = [Math]::Min([Math]::Max(0, [int]$i), $list.Items.Count - 1)
        $list.ScrollIntoView($list.SelectedItem)
        Update-WTSDetail
    }
}
$sync.ActSettings = [Action[object]]{ param($d) Show-WTSSettingsUi }
$sync.ActAbout = [Action[object]]{ param($d) Show-WTSAboutUi }

# Hide the popup when the terminal is no longer the foreground window.
$global:wtasTimer = New-Object System.Windows.Threading.DispatcherTimer
$global:wtasTimer.Interval = [TimeSpan]::FromMilliseconds(60)
$global:wtasTimer.Add_Tick({
    try {
        $win = $global:wtasWin
        if (-not $win.IsVisible -or $sync.TargetHwnd -eq [IntPtr]::Zero) { return }
        # Hide when the terminal is no longer the foreground window.
        if ([WTSNative]::GetForegroundWindow() -ne $sync.TargetHwnd) { $win.Hide(); $sync.Hidden = $true; $global:wtasRef = $null; return }
        $ref = $global:wtasRef
        if (-not $ref) { return }
        $tr = New-Object WTSNative+RECT
        if (-not [WTSNative]::GetWindowRect($sync.TargetHwnd, [ref]$tr)) { return }
        $w = $tr.Right - $tr.Left; $h = $tr.Bottom - $tr.Top
        # Minimized or resized: the anchor is no longer valid, hide until the next trigger.
        if ($tr.Left -le -30000 -or $w -ne $ref.W -or $h -ne $ref.H) {
            $win.Hide(); $sync.Hidden = $true; $global:wtasRef = $null; return
        }
        $dx = $tr.Left - $ref.L; $dy = $tr.Top - $ref.T
        if ($dx -ne 0 -or $dy -ne 0) {
            if ($global:wtasOnMove -eq 'hide') {
                $win.Hide(); $sync.Hidden = $true; $global:wtasRef = $null
            } else {
                # Window moved: move the popup by the same offset (HWND_TOPMOST; NOSIZE | NOACTIVATE | SHOWWINDOW).
                $nx = $ref.X + $dx; $ny = $ref.Y + $dy
                [void][WTSNative]::SetWindowPos($global:wtasHwnd, [IntPtr](-1), $nx, $ny, 0, 0, 0x0001 -bor 0x0010 -bor 0x0040)
                $ref.L = $tr.Left; $ref.T = $tr.Top; $ref.X = $nx; $ref.Y = $ny
            }
        }
    } catch { }
})
$global:wtasTimer.Start()

$sync.Dispatcher = [System.Windows.Threading.Dispatcher]::CurrentDispatcher
[void]$sync.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::ApplicationIdle, [Action]{ try { [void](Initialize-WTSKeys) } catch { } })
$sync.Ready = $true
[System.Windows.Threading.Dispatcher]::Run()
