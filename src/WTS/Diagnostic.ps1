# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
# Run inside a Windows Terminal PowerShell tab:  .\Diagnostic.ps1
$ErrorActionPreference = 'Continue'
Import-Module (Join-Path $PSScriptRoot 'WTS.psd1') -Force -DisableNameChecking

function Say($ok, $msg) { Write-Host ('  [{0}] {1}' -f $(if ($ok) { 'OK ' } else { 'FAIL' }), $msg) -ForegroundColor $(if ($ok) { 'Green' } else { 'Red' }) }

Write-Host '1. Environment' -ForegroundColor Yellow
Say ($Host.Name -eq 'ConsoleHost') "Host: $($Host.Name) (needs ConsoleHost)"
Say ([bool]$env:WT_SESSION) "Running inside Windows Terminal (WT_SESSION set)"
$psr = Get-Module PSReadLine; if (-not $psr) { Import-Module PSReadLine; $psr = Get-Module PSReadLine }
Say ($psr -and $psr.Version -ge [version]'2.0') "PSReadLine $($psr.Version)"

Write-Host '2. Completion engine' -ForegroundColor Yellow
$r = @(WTS-CompletionTest -Line 'Get-Chi')
Say ($r.Count -gt 0) "Candidates for 'Get-Chi': $($r.Count) (first: $($r[0].Display))"

$r = @(WTS-CompletionTest -Line 'git ch')
Say ($r.Count -gt 0) "Tool provider, 'git ch': $($r.Count) candidates (first: $($r[0].Display))"
$r = @(WTS-CompletionTest -Line 'gcm')
Say ($r.Count -gt 0) "Fuzzy provider, 'gcm': $($r.Count) candidates (first: $($r[0].Display))"
$al = @(WTS-Alias -Name 'ls')
Say ($al.Count -gt 0) "Aliases: ls -> $($al[0].Command)"

Write-Host '3. Enable + popup' -ForegroundColor Yellow
WTS-Enable
$st = WTS-Status
Say $st.UiRunning "Overlay UI thread running $(if ($st.UiError) { '- ' + $st.UiError })"
Say ($st.Handlers -gt 10) "Key handlers registered: $($st.Handlers)"
Write-Host '   Showing a test popup for 5 seconds (watch just below the cursor)...'
WTS-PopupTest -Seconds 5

Write-Host '4. Manual test' -ForegroundColor Yellow
Write-Host '   Type  get-ch  then press Ctrl+Space (or just type: it pops up automatically).'
Write-Host '   For a trace set  $env:WTS_DEBUG=1  and read  $env:TEMP\WTS.log'
$st | Format-List
