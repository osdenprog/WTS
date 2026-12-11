# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Settings window (dot-sourced by ui\UiThread.ps1, so it runs
# on the UI thread). Writes %APPDATA%\WTS\settings.json; the shell
# picks the change up automatically on the next trigger.
#------------------------------------------------------------------------------
$global:wtasSettingsWin = $null

function global:Show-WTSSettingsUi {
    # Get the popup out of the way (it is Topmost and would cover this window).
    try { $global:wtasWin.Hide(); $sync.Hidden = $true } catch { }
    if ($global:wtasSettingsWin) { try { $global:wtasSettingsWin.Topmost = $true; [void]$global:wtasSettingsWin.Activate(); return } catch { $global:wtasSettingsWin = $null } }

    $cur = $sync.BaseJson | ConvertFrom-Json
    # Same colors as the popup: terminal theme when enabled, else the dark/light palette in use.
    $c = if ($sync.Settings.useTerminalTheme) { $sync.Settings.colors } else { $sync.Palettes[$global:wtasMode] }
    $xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
 Title="WTS Settings" Width="460" SizeToContent="Height" WindowStartupLocation="CenterScreen"
 ResizeMode="NoResize" Topmost="True" FontFamily="Segoe UI" FontSize="12" Background="$($c.panelBackground)" Foreground="$($c.text)">
 <Window.Resources>
  <Style TargetType="TextBox"><Setter Property="Background" Value="$($c.detailBackground)"/><Setter Property="Foreground" Value="$($c.text)"/><Setter Property="BorderBrush" Value="$($c.panelBorder)"/><Setter Property="CaretBrush" Value="$($c.text)"/><Setter Property="Padding" Value="4,2"/></Style>
  <Style TargetType="Button"><Setter Property="Background" Value="$($c.itemSelectedBackground)"/><Setter Property="Foreground" Value="$($c.text)"/><Setter Property="BorderThickness" Value="0"/></Style>
 </Window.Resources>
 <StackPanel Margin="16">
  <TextBlock Text="WTS" FontSize="18" FontWeight="SemiBold" Foreground="$($c.accent)" Margin="0,0,0,10"/>
  <CheckBox x:Name="ChkEnabled" Content="Enabled" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkTheme" Content="Use Windows Terminal theme (when off, a dark/light toggle appears in the popup)" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkAuto" Content="Show suggestions while typing" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkDetails" Content="Show details panel" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkResize" Content="Allow resizing the popup with the mouse (drag edges and corners; double-click an edge to reset)" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkZoom" Content="Zoom the popup: Ctrl + mouse wheel over it changes the font size" Foreground="$($c.text)" Margin="0,4"/>
  <Grid Margin="0,8,0,0">
   <Grid.ColumnDefinitions><ColumnDefinition Width="140"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
   <Grid.RowDefinitions>
    <RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/>
   </Grid.RowDefinitions>
   <TextBlock Grid.Row="0" Text="Min input chars" Margin="0,6"/><TextBox x:Name="TxtMin" Grid.Row="0" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="1" Text="Max items" Margin="0,6"/><TextBox x:Name="TxtMax" Grid.Row="1" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="2" Text="Font family" Margin="0,6"/><TextBox x:Name="TxtFont" Grid.Row="2" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="3" Text="Font size" Margin="0,6"/><TextBox x:Name="TxtSize" Grid.Row="3" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="4" Text="Popup width" Margin="0,6"/><TextBox x:Name="TxtWidth" Grid.Row="4" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="5" Text="Open key" Margin="0,6"/><TextBox x:Name="TxtKey" Grid.Row="5" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="6" Text="File/folder icons" Margin="0,6" ToolTip="Auto = Nerd Font icons when the Windows Terminal font is a Nerd Font"/>
   <StackPanel Grid.Row="6" Grid.Column="1" Orientation="Horizontal" Margin="0,5">
    <RadioButton x:Name="RbIconAuto" Content="Auto" GroupName="icons" Foreground="$($c.text)" Margin="0,0,14,0"/>
    <RadioButton x:Name="RbIconNerd" Content="Nerd Font" GroupName="icons" Foreground="$($c.text)" Margin="0,0,14,0"/>
    <RadioButton x:Name="RbIconLetters" Content="Letters (D / F)" GroupName="icons" Foreground="$($c.text)"/>
   </StackPanel>
  </Grid>
  <TextBlock Text="WTS - original idea and base code by OSden GK init. Free for noncommercial use; commercial use requires a license." Foreground="$($c.muted)" FontSize="10.5" TextWrapping="Wrap" Margin="0,12,0,0"/>
  <TextBlock x:Name="TxtStatus" Foreground="$($c.accent)" Margin="0,10,0,0" TextWrapping="Wrap"/>
  <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,12,0,0">
   <Button x:Name="BtnReset" Content="Reset to defaults" Width="120" Padding="8,4" Margin="0,0,8,0"/>
   <Button x:Name="BtnSave" Content="Save" Width="90" Padding="8,4"/>
  </StackPanel>
 </StackPanel>
</Window>
"@
    $w = [System.Windows.Markup.XamlReader]::Parse($xaml)
    $global:wtasSettingsWin = $w
    $f = { param($n) $w.FindName($n) }
    (& $f 'ChkEnabled').IsChecked = [bool]$cur.enabled
    (& $f 'ChkAuto').IsChecked = [bool]$cur.autoTrigger
    (& $f 'ChkTheme').IsChecked = [bool]$cur.useTerminalTheme
    (& $f 'ChkDetails').IsChecked = [bool]$cur.showDetailsPanel
    (& $f 'ChkZoom').IsChecked = [bool]$cur.zoomOnWheel
    (& $f 'ChkResize').IsChecked = [bool]$cur.resizable
    (& $f 'TxtMin').Text = [string]$cur.minInputChars
    (& $f 'TxtMax').Text = [string]$cur.maxItems
    (& $f 'TxtFont').Text = [string]$cur.fontFamily
    (& $f 'TxtSize').Text = [string]$cur.fontSize
    (& $f 'TxtWidth').Text = [string]$cur.position.width
    (& $f 'TxtKey').Text = [string]$cur.keyBindings.open
    switch ([string]$cur.icons) {
        'nerd'    { (& $f 'RbIconNerd').IsChecked = $true }
        'letters' { (& $f 'RbIconLetters').IsChecked = $true }
        default   { (& $f 'RbIconAuto').IsChecked = $true }
    }

    (& $f 'BtnSave').Add_Click(({
        $status = $w.FindName('TxtStatus')
        try {
            $cur.enabled = [bool]$w.FindName('ChkEnabled').IsChecked
            $cur.autoTrigger = [bool]$w.FindName('ChkAuto').IsChecked
            $cur.useTerminalTheme = [bool]$w.FindName('ChkTheme').IsChecked
            $cur.showDetailsPanel = [bool]$w.FindName('ChkDetails').IsChecked
            $cur.zoomOnWheel = [bool]$w.FindName('ChkZoom').IsChecked
            $cur.resizable = [bool]$w.FindName('ChkResize').IsChecked
            $cur.minInputChars = [int]$w.FindName('TxtMin').Text
            $cur.maxItems = [Math]::Max(1, [int]$w.FindName('TxtMax').Text)
            $cur.fontFamily = [string]$w.FindName('TxtFont').Text
            $cur.fontSize = [double]$w.FindName('TxtSize').Text
            $cur.position.width = [int]$w.FindName('TxtWidth').Text
            $cur.keyBindings.open = [string]$w.FindName('TxtKey').Text
            $cur.icons = if ($w.FindName('RbIconNerd').IsChecked) { 'nerd' } elseif ($w.FindName('RbIconLetters').IsChecked) { 'letters' } else { 'auto' }
            $dir = Split-Path -Parent $sync.SettingsPath
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            $cur | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $sync.SettingsPath -Encoding UTF8
            $w.Close()
        } catch {
            $status.Text = 'Save failed: ' + $_.Exception.Message
        }
    }).GetNewClosure())
    (& $f 'BtnReset').Add_Click(({
        try { if (Test-Path -LiteralPath $sync.SettingsPath) { Remove-Item -LiteralPath $sync.SettingsPath -Force } } catch { }
        $w.Close()
    }).GetNewClosure())
    $w.Add_Closed({ $global:wtasSettingsWin = $null })
    $w.Show()
    [void]$w.Activate()
}
