# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - About window (dot-sourced by ui\UiThread.ps1, runs on the UI thread).
# Shows version, author and licensing terms, themed like the popup.
#------------------------------------------------------------------------------
$global:wtasAboutWin = $null

function global:Show-WTSAboutUi {
    # Get the popup out of the way (it is Topmost and would cover this window).
    try { $global:wtasWin.Hide(); $sync.Hidden = $true } catch { }
    if ($global:wtasAboutWin) { try { $global:wtasAboutWin.Topmost = $true; [void]$global:wtasAboutWin.Activate(); return } catch { $global:wtasAboutWin = $null } }

    $c = if ($sync.Settings.useTerminalTheme) { $sync.Settings.colors } else { $sync.Palettes[$global:wtasMode] }
    $ver = [string]$sync.Version
    $licPath = @('..\LICENSE', '..\..\LICENSE') |
        ForEach-Object { Join-Path $sync.ModuleRoot $_ } |
        Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1

    $xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
 Title="About WTS" Width="500" SizeToContent="Height" WindowStartupLocation="CenterScreen"
 ResizeMode="NoResize" Topmost="True" FontFamily="Segoe UI" FontSize="12"
 Background="$($c.panelBackground)" Foreground="$($c.text)">
 <Window.Resources>
  <Style TargetType="Button"><Setter Property="Background" Value="$($c.itemSelectedBackground)"/><Setter Property="Foreground" Value="$($c.text)"/><Setter Property="BorderThickness" Value="0"/><Setter Property="Padding" Value="10,4"/><Setter Property="Margin" Value="8,0,0,0"/></Style>
 </Window.Resources>
 <StackPanel Margin="18">
  <TextBlock Text="WTS" FontSize="26" FontWeight="SemiBold" Foreground="$($c.accent)"/>
  <TextBlock Text="Version $ver" Foreground="$($c.muted)" Margin="0,2,0,0"/>
  <TextBlock Text="Windows Terminal Smart: smart autocomplete / autosuggest popup for Windows Terminal (PowerShell, DOS, Git, etc.)." TextWrapping="Wrap" Margin="0,8,0,0"/>

  <TextBlock Text="Author" FontWeight="SemiBold" Foreground="$($c.accent)" Margin="0,16,0,3"/>
  <TextBlock Text="Original idea and base code by OSden GK init." TextWrapping="Wrap"/>
  <TextBlock Text="Contact: osdenprog@proton.me" Margin="0,2,0,0"/>
  <TextBlock Text="Repository: https://github.com/osdenprog/WTS" Margin="0,2,0,0"/>

  <TextBlock Text="License" FontWeight="SemiBold" Foreground="$($c.accent)" Margin="0,16,0,3"/>
  <TextBlock Text="WTS Noncommercial License with Attribution 1.0" FontWeight="SemiBold" TextWrapping="Wrap"/>
  <TextBlock TextWrapping="Wrap" Margin="0,4,0,0" Text="- Free to use, modify and share for noncommercial purposes: personal use, study, research, non-profit work, and individuals using it as a personal tool."/>
  <TextBlock TextWrapping="Wrap" Margin="0,3,0,0" Text="- Commercial use (for-profit companies, or any product or service that is sold or monetized) requires a paid license from the Author."/>
  <TextBlock TextWrapping="Wrap" Margin="0,3,0,0" Text="- Every copy, fork or derivative must keep the license and this notice: Based on WTS. Original idea and base code by OSden GK init."/>
  <TextBlock TextWrapping="Wrap" Margin="0,3,0,0" Text="- The name WTS (WTS : Windows Terminal Smart, the WTS- prefix, the logo) belongs to the Author: a fork or similar application must use another name, or buy the name / application from the Author."/>
  <TextBlock TextWrapping="Wrap" Margin="0,3,0,0" Text="- Contributions may be relicensed by the Author. Provided as is, without warranty. Governing law: State of Delaware, USA."/>
  <TextBlock TextWrapping="Wrap" Margin="0,8,0,0" Foreground="$($c.muted)" Text="Source-available license, not OSI open source. Full text: the LICENSE file. Commercial licensing: osdenprog@proton.me."/>

  <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,18,0,0">
   <Button x:Name="BtnGit" Content="Open GitHub"/>
   <Button x:Name="BtnMail" Content="Commercial license"/>
   <Button x:Name="BtnLic" Content="Open LICENSE"/>
   <Button x:Name="BtnClose" Content="Close"/>
  </StackPanel>
 </StackPanel>
</Window>
"@
    $w = [System.Windows.Markup.XamlReader]::Parse($xaml)
    $global:wtasAboutWin = $w
    $w.FindName('BtnGit').Add_Click({ try { Start-Process 'https://github.com/osdenprog/WTS' } catch { } })
    $w.FindName('BtnMail').Add_Click({ try { Start-Process 'mailto:osdenprog@proton.me?subject=WTS%20commercial%20license' } catch { } })
    if ($licPath) {
        $w.FindName('BtnLic').Add_Click(({ try { Start-Process -FilePath 'notepad.exe' -ArgumentList ('"' + $licPath + '"') } catch { } }).GetNewClosure())
    } else {
        $w.FindName('BtnLic').Visibility = 'Collapsed'
    }
    $w.FindName('BtnClose').Add_Click(({ $w.Close() }).GetNewClosure())
    $w.Add_Closed({ $global:wtasAboutWin = $null })
    $w.Show()
    [void]$w.Activate()
}
