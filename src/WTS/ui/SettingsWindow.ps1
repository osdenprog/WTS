# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Settings window (dot-sourced by ui\UiThread.ps1, so it runs
# on the UI thread). Writes %APPDATA%\WTS\settings.json; the shell
# picks the change up automatically on the next trigger.
#------------------------------------------------------------------------------
$global:wtasSettingsWin = $null

function global:Set-WTSJsonProp {
    # Sets a property of a parsed-JSON object, creating it when an older settings file lacks it.
    param($Obj, [string]$Name, $Value)
    if ($Obj.PSObject.Properties[$Name]) { $Obj.$Name = $Value }
    else { Add-Member -InputObject $Obj -NotePropertyName $Name -NotePropertyValue $Value }
}

function global:Get-WTSJsonBool {
    param($Obj, [string]$Name, [bool]$Default)
    if ($Obj -and $Obj.PSObject.Properties[$Name]) { return [bool]$Obj.$Name }
    return $Default
}

function global:Get-WTSJsonMode {
    # "auto" | "manual" | "off" from a provider entry that may be true/false (older files) or a mode string.
    param($Obj, [string]$Name, [string]$Default)
    if (-not ($Obj -and $Obj.PSObject.Properties[$Name])) { return $Default }
    $v = $Obj.$Name
    if ($v -is [bool]) { if ($v) { return 'auto' } else { return 'off' } }
    $t = ([string]$v).ToLowerInvariant()
    if (@('auto', 'manual', 'off') -contains $t) { return $t }
    return $Default
}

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
 Title="WTS Settings" Width="540" SizeToContent="Height" WindowStartupLocation="CenterScreen"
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
  <CheckBox x:Name="ChkEnterComp" Content="Enter inserts the highlighted suggestion (off: Enter runs what you typed; Tab or double-click completes)" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkDetails" Content="Show details panel" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkResize" Content="Allow resizing the popup with the mouse (drag edges and corners; double-click an edge to reset)" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkZoom" Content="Zoom the popup: Ctrl + mouse wheel over it changes the font size" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkLearn" Content="Learn from my choices (items I pick rank higher, per command and per folder)" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkHighlight" Content="Highlight the letters I typed in the list" Foreground="$($c.text)" Margin="0,4"/>
  <StackPanel Orientation="Horizontal" Margin="0,4" ToolTip="Fuzzy matching: gcm finds Get-Command. Start state of the F switch in the popup footer: On = asked on every key, Switch = off until you press the fuzzy key or click F (Ctrl+Space still includes it), Never = not used.">
   <TextBlock Text="Fuzzy matching" Width="150" VerticalAlignment="Center"/>
   <RadioButton x:Name="RbFuzzyAuto" Content="On" GroupName="fz" Foreground="$($c.text)" Margin="0,0,14,0"/>
   <RadioButton x:Name="RbFuzzyManual" Content="Switch (default)" GroupName="fz" Foreground="$($c.text)" Margin="0,0,14,0"/>
   <RadioButton x:Name="RbFuzzyOff" Content="Never" GroupName="fz" Foreground="$($c.text)"/>
  </StackPanel>
  <StackPanel Orientation="Horizontal" Margin="0,4" ToolTip="Earlier commands from your history. Start state of the H switch in the popup footer: On = asked on every key, Switch = off until you press the history key or click H (Ctrl+Space still includes it), Never = not used.">
   <TextBlock Text="History" Width="150" VerticalAlignment="Center"/>
   <RadioButton x:Name="RbHistAuto" Content="On" GroupName="hs" Foreground="$($c.text)" Margin="0,0,14,0"/>
   <RadioButton x:Name="RbHistManual" Content="Switch (default)" GroupName="hs" Foreground="$($c.text)" Margin="0,0,14,0"/>
   <RadioButton x:Name="RbHistOff" Content="Never" GroupName="hs" Foreground="$($c.text)"/>
  </StackPanel>
  <CheckBox x:Name="ChkWorker" Content="Background worker: slow lookups run on another thread (restart the tab to apply)" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkSkip" Content="Skip popup updates while more keys are waiting (smoother typing on slow computers)" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkPaste" Content="Pause the popup while pasting (no suggestion for every pasted character)" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkTool" Content="Help for git, npm, docker, kubectl, winget, dotnet, gh, pip and Windows tools" Foreground="$($c.text)" Margin="0,4"/>
  <CheckBox x:Name="ChkSnippet" Content="My snippets (defined in settings.json)" Foreground="$($c.text)" Margin="0,4"/>
  <Grid Margin="0,8,0,0">
   <Grid.ColumnDefinitions><ColumnDefinition Width="140"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
   <Grid.RowDefinitions>
    <RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/>
   </Grid.RowDefinitions>
   <TextBlock Grid.Row="0" Text="Min input chars" Margin="0,6"/><TextBox x:Name="TxtMin" Grid.Row="0" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="1" Text="Max items" Margin="0,6"/><TextBox x:Name="TxtMax" Grid.Row="1" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="2" Text="Font family" Margin="0,6"/><TextBox x:Name="TxtFont" Grid.Row="2" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="3" Text="Font size" Margin="0,6"/><TextBox x:Name="TxtSize" Grid.Row="3" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="4" Text="Popup width" Margin="0,6"/><TextBox x:Name="TxtWidth" Grid.Row="4" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="5" Text="Open key" Margin="0,6"/><TextBox x:Name="TxtKey" Grid.Row="5" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="6" Text="Fuzzy key" Margin="0,6"/><TextBox x:Name="TxtKeyFuzzy" Grid.Row="6" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="7" Text="History key" Margin="0,6"/><TextBox x:Name="TxtKeyHist" Grid.Row="7" Grid.Column="1" Margin="0,3"/>
   <TextBlock Grid.Row="8" Text="File/folder icons" Margin="0,6" ToolTip="Auto = Nerd Font icons when the Windows Terminal font is a Nerd Font"/>
   <StackPanel Grid.Row="8" Grid.Column="1" Orientation="Horizontal" Margin="0,5">
    <RadioButton x:Name="RbIconAuto" Content="Auto" GroupName="icons" Foreground="$($c.text)" Margin="0,0,14,0"/>
    <RadioButton x:Name="RbIconNerd" Content="Nerd Font" GroupName="icons" Foreground="$($c.text)" Margin="0,0,14,0"/>
    <RadioButton x:Name="RbIconLetters" Content="Letters (D / F)" GroupName="icons" Foreground="$($c.text)"/>
   </StackPanel>
  </Grid>
  <TextBlock Text="WTS - original idea and base code by OSden GK init. Free for noncommercial use; commercial use requires a license." Foreground="$($c.muted)" FontSize="10.5" TextWrapping="Wrap" Margin="0,12,0,0"/>
  <TextBlock x:Name="TxtStatus" Foreground="$($c.accent)" Margin="0,10,0,0" TextWrapping="Wrap"/>
  <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,12,0,0">
   <Button x:Name="BtnExport" Content="Export..." Width="80" Padding="8,4" Margin="0,0,8,0" ToolTip="Save these settings to a file (to copy to another computer)"/>
   <Button x:Name="BtnImport" Content="Import..." Width="80" Padding="8,4" Margin="0,0,8,0" ToolTip="Load settings from a file made with Export (the current ones are kept as settings.json.bak)"/>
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
    (& $f 'ChkEnterComp').IsChecked = (Get-WTSJsonBool $cur 'enterCompletes' $false)
    (& $f 'ChkTheme').IsChecked = [bool]$cur.useTerminalTheme
    (& $f 'ChkDetails').IsChecked = [bool]$cur.showDetailsPanel
    (& $f 'ChkZoom').IsChecked = [bool]$cur.zoomOnWheel
    (& $f 'ChkResize').IsChecked = [bool]$cur.resizable
    $prov = $null
    if ($cur.PSObject.Properties['providers']) { $prov = $cur.providers }
    (& $f 'ChkLearn').IsChecked = (Get-WTSJsonBool $cur 'learning' $true)
    (& $f 'ChkHighlight').IsChecked = (Get-WTSJsonBool $cur 'highlightMatch' $true)
    switch (Get-WTSJsonMode $prov 'FuzzyProvider' 'manual') { 'auto' { (& $f 'RbFuzzyAuto').IsChecked = $true } 'off' { (& $f 'RbFuzzyOff').IsChecked = $true } default { (& $f 'RbFuzzyManual').IsChecked = $true } }
    switch (Get-WTSJsonMode $prov 'HistoryProvider' 'manual') { 'auto' { (& $f 'RbHistAuto').IsChecked = $true } 'off' { (& $f 'RbHistOff').IsChecked = $true } default { (& $f 'RbHistManual').IsChecked = $true } }
    $perf = $null
    if ($cur.PSObject.Properties['performance']) { $perf = $cur.performance }
    (& $f 'ChkWorker').IsChecked = (Get-WTSJsonBool $perf 'backgroundWorker' $true)
    (& $f 'ChkSkip').IsChecked = (Get-WTSJsonBool $perf 'skipWhileTyping' $true)
    (& $f 'ChkPaste').IsChecked = (Get-WTSJsonBool $perf 'pastePause' $true)
    (& $f 'TxtKeyFuzzy').Text = $(if ($cur.keyBindings.PSObject.Properties['fuzzy']) { [string]$cur.keyBindings.fuzzy } else { 'Ctrl+f' })
    (& $f 'TxtKeyHist').Text = $(if ($cur.keyBindings.PSObject.Properties['history']) { [string]$cur.keyBindings.history } else { 'Ctrl+h' })
    (& $f 'ChkTool').IsChecked = (Get-WTSJsonBool $prov 'ToolProvider' $true)
    (& $f 'ChkSnippet').IsChecked = (Get-WTSJsonBool $prov 'SnippetProvider' $true)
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
            Set-WTSJsonProp $cur 'enterCompletes' ([bool]$w.FindName('ChkEnterComp').IsChecked)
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
            Set-WTSJsonProp $cur 'learning' ([bool]$w.FindName('ChkLearn').IsChecked)
            Set-WTSJsonProp $cur 'highlightMatch' ([bool]$w.FindName('ChkHighlight').IsChecked)
            if (-not $cur.PSObject.Properties['providers'] -or -not $cur.providers) { Set-WTSJsonProp $cur 'providers' ([pscustomobject]@{}) }
            $fzMode = if ($w.FindName('RbFuzzyAuto').IsChecked) { 'auto' } elseif ($w.FindName('RbFuzzyOff').IsChecked) { 'off' } else { 'manual' }
            $hsMode = if ($w.FindName('RbHistAuto').IsChecked) { 'auto' } elseif ($w.FindName('RbHistOff').IsChecked) { 'off' } else { 'manual' }
            Set-WTSJsonProp $cur.providers 'FuzzyProvider' $fzMode
            Set-WTSJsonProp $cur.providers 'HistoryProvider' $hsMode
            if (-not $cur.PSObject.Properties['performance'] -or -not $cur.performance) { Set-WTSJsonProp $cur 'performance' ([pscustomobject]@{}) }
            Set-WTSJsonProp $cur.performance 'backgroundWorker' ([bool]$w.FindName('ChkWorker').IsChecked)
            Set-WTSJsonProp $cur.performance 'skipWhileTyping' ([bool]$w.FindName('ChkSkip').IsChecked)
            Set-WTSJsonProp $cur.performance 'pastePause' ([bool]$w.FindName('ChkPaste').IsChecked)
            Set-WTSJsonProp $cur.keyBindings 'fuzzy' ([string]$w.FindName('TxtKeyFuzzy').Text)
            Set-WTSJsonProp $cur.keyBindings 'history' ([string]$w.FindName('TxtKeyHist').Text)
            Set-WTSJsonProp $cur 'version' 3
            Set-WTSJsonProp $cur.providers 'ToolProvider' ([bool]$w.FindName('ChkTool').IsChecked)
            Set-WTSJsonProp $cur.providers 'SnippetProvider' ([bool]$w.FindName('ChkSnippet').IsChecked)
            $cur.icons = if ($w.FindName('RbIconNerd').IsChecked) { 'nerd' } elseif ($w.FindName('RbIconLetters').IsChecked) { 'letters' } else { 'auto' }
            $dir = Split-Path -Parent $sync.SettingsPath
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            $cur | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $sync.SettingsPath -Encoding UTF8
            $w.Close()
        } catch {
            $status.Text = 'Save failed: ' + $_.Exception.Message
        }
    }).GetNewClosure())
    (& $f 'BtnExport').Add_Click(({
        $status = $w.FindName('TxtStatus')
        try {
            $dlg = New-Object Microsoft.Win32.SaveFileDialog
            $dlg.Title = 'Export WTS settings'; $dlg.Filter = 'WTS settings (*.json)|*.json'
            $dlg.FileName = 'WTS-settings-' + (Get-Date -Format 'yyyyMMdd') + '.json'
            if ($dlg.ShowDialog($w)) {
                $obj = $sync.BaseJson | ConvertFrom-Json
                Add-Member -InputObject $obj -NotePropertyName exportedBy -NotePropertyValue 'WTS settings window' -Force
                $obj | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $dlg.FileName -Encoding UTF8
                $status.Text = 'Exported to ' + $dlg.FileName
            }
        } catch { $status.Text = 'Export failed: ' + $_.Exception.Message }
    }).GetNewClosure())
    (& $f 'BtnImport').Add_Click(({
        $status = $w.FindName('TxtStatus')
        try {
            $dlg = New-Object Microsoft.Win32.OpenFileDialog
            $dlg.Title = 'Import WTS settings'; $dlg.Filter = 'WTS settings (*.json)|*.json|All files (*.*)|*.*'
            if ($dlg.ShowDialog($w)) {
                $obj = Get-Content -LiteralPath $dlg.FileName -Raw | ConvertFrom-Json
                $known = @('enabled', 'autoTrigger', 'minInputChars', 'maxItems', 'popupTheme', 'icons', 'fontFamily', 'keyBindings', 'position')
                $hits = @($obj.PSObject.Properties | Where-Object { $known -contains $_.Name })
                if ($hits.Count -eq 0) { $status.Text = 'This file does not look like a WTS settings file.'; return }
                if (Test-Path -LiteralPath $sync.SettingsPath) { Copy-Item -LiteralPath $sync.SettingsPath -Destination ($sync.SettingsPath + '.bak') -Force }
                if ($obj.PSObject.Properties['usage']) {
                    $up = Join-Path (Join-Path $env:APPDATA 'WTS') 'usage.json'
                    $obj.usage | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $up -Encoding UTF8
                    $obj.PSObject.Properties.Remove('usage')
                }
                if ($obj.PSObject.Properties['exportedBy']) { $obj.PSObject.Properties.Remove('exportedBy') }
                New-Item -ItemType Directory -Force -Path (Split-Path -Parent $sync.SettingsPath) | Out-Null
                $obj | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $sync.SettingsPath -Encoding UTF8
                $w.Close()
            }
        } catch { $status.Text = 'Import failed: ' + $_.Exception.Message }
    }).GetNewClosure())
    (& $f 'BtnReset').Add_Click(({
        try { if (Test-Path -LiteralPath $sync.SettingsPath) { Remove-Item -LiteralPath $sync.SettingsPath -Force } } catch { }
        $w.Close()
    }).GetNewClosure())
    $w.Add_Closed({ $global:wtasSettingsWin = $null })
    $w.Show()
    [void]$w.Activate()
}
