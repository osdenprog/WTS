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
        'Keyword' { 'K' } default { '.' }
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
$detailVis = if ($showDetails) { 'Visible' } else { 'Collapsed' }
$detailCol = if ($showDetails) { '0.85*' } else { '0' }
$gear = [string][char]0x2699
$infoGlyph = [string][char]0x24D8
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
 FontFamily="$($s.fontFamily)" FontSize="$($s.fontSize)">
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
   <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="24"/></Grid.RowDefinitions>
   <Grid Grid.Row="0">
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="$detailCol"/></Grid.ColumnDefinitions>
    <ListBox x:Name="Items" Grid.Column="0" Background="Transparent" Foreground="$($c.text)" BorderThickness="0"
     Padding="4" Focusable="False" IsHitTestVisible="False" MaxHeight="$lbMax"
     ScrollViewer.VerticalScrollBarVisibility="Hidden" ScrollViewer.HorizontalScrollBarVisibility="Disabled"/>
    <Border x:Name="DetailPanel" Grid.Column="1" Background="$($c.detailBackground)" Padding="10,8" Visibility="$detailVis" MaxHeight="$lbMax" ClipToBounds="True">
     <StackPanel>
      <TextBlock x:Name="DetailTitle" Foreground="$($c.detailTitle)" FontWeight="SemiBold" TextWrapping="Wrap" Margin="0,0,0,6"/>
      <TextBlock x:Name="Detail" Foreground="$($c.detailText)" TextWrapping="Wrap" FontSize="12"/>
     </StackPanel>
    </Border>
   </Grid>
   <Border x:Name="FooterBorder" Grid.Row="1" Background="$($c.footerBackground)" Padding="8,0">
    <DockPanel>
     <Button x:Name="Gear" Content="$gear" DockPanel.Dock="Right" Width="22" Height="20" Padding="0" FontSize="12"
      Foreground="$($c.muted)" Background="Transparent" BorderThickness="0" Cursor="Hand" ToolTip="Settings"/>
     <Button x:Name="ModeBtn" Content="$modeGlyph" DockPanel.Dock="Right" Width="22" Height="20" Padding="0" FontSize="12"
      FontFamily="Segoe UI Symbol" Foreground="$($c.muted)" Background="Transparent" BorderThickness="0" Cursor="Hand"
      Visibility="$modeVis" ToolTip="Switch dark / light popup"/>
     <Button x:Name="AboutBtn" Content="$infoGlyph" DockPanel.Dock="Right" Width="22" Height="20" Padding="0" FontSize="12"
      FontFamily="Segoe UI Symbol" Foreground="$($c.muted)" Background="Transparent" BorderThickness="0" Cursor="Hand"
      ToolTip="About WTS: version, author, license"/>
     <TextBlock x:Name="Hint" Text="Up/Down navigate   Enter/Tab insert   Esc close   Ctrl+Space open" Foreground="$($c.muted)" FontSize="10.5" VerticalAlignment="Center"/>
    </DockPanel>
   </Border>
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
    if ($tip.Length -gt 500) { $tip = $tip.Substring(0, 500) + '...' }
    $global:wtasDetail.Text = $tip
}

$global:wtasWin.FindName('Gear').Add_Click({ Show-WTSSettingsUi })
$global:wtasWin.FindName('AboutBtn').Add_Click({ Show-WTSAboutUi })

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
    $w.FindName('AboutBtn').Foreground = ConvertTo-WTSBrush $p.muted
    $mb = $w.FindName('ModeBtn')
    $mb.Foreground = ConvertTo-WTSBrush $p.muted
    $mb.Content = if ($Mode -eq 'light') { $global:wtasSun } else { $global:wtasMoon }
    $global:wtasDetailTitle.Foreground = ConvertTo-WTSBrush $p.detailTitle
    $global:wtasDetail.Foreground = ConvertTo-WTSBrush $p.detailText
    $global:wtasList.Foreground = ConvertTo-WTSBrush $p.text
    $global:wtasBrushText = ConvertTo-WTSBrush $p.text
    $global:wtasBrushAccent = ConvertTo-WTSBrush $p.accent
    foreach ($lbi in $global:wtasList.Items) {
        $sp = $lbi.Content
        $sp.Children[0].Foreground = $global:wtasBrushAccent
        $sp.Children[1].Foreground = $global:wtasBrushText
    }
}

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
                $k.Text = (Get-WTSNerdIcon $it.Kind $it.Display); $k.FontFamily = $global:wtasIconFont; $k.Width = 24
            } else {
                $k.Text = (Get-WTSGlyph $it.Kind); $k.Width = 18; $k.FontWeight = 'Bold'
            }
            $k.Foreground = $global:wtasBrushAccent
            $t = New-Object System.Windows.Controls.TextBlock
            $t.Text = $it.Display; $t.Foreground = $global:wtasBrushText
            $sp = New-Object System.Windows.Controls.StackPanel
            $sp.Orientation = 'Horizontal'
            [void]$sp.Children.Add($k); [void]$sp.Children.Add($t)
            $lbi = New-Object System.Windows.Controls.ListBoxItem
            $lbi.Content = $sp; $lbi.Tag = $it
            [void]$list.Items.Add($lbi)
        }
        if ($list.Items.Count -eq 0) { $global:wtasWin.Hide(); $sync.Hidden = $true; return }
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
        if ($y + $h -gt $mi.rcWork.Bottom) { $y = [int]$d.RowTop - $h - 2 }
        if ($y -lt $mi.rcWork.Top) { $y = $mi.rcWork.Top }
        # HWND_TOPMOST(-1); SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW
        [void][WTSNative]::SetWindowPos($hwnd, [IntPtr](-1), $x, $y, 0, 0, 0x0001 -bor 0x0010 -bor 0x0040)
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
$sync.Ready = $true
[System.Windows.Threading.Dispatcher]::Run()
