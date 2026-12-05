# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - PowerShell autosuggest popup for Windows Terminal
#   Import-Module WTS ; Enable-WTS
#------------------------------------------------------------------------------
$script:WTSModuleRoot = $PSScriptRoot

. (Join-Path $script:WTSModuleRoot 'core\TerminalTheme.ps1')
. (Join-Path $script:WTSModuleRoot 'core\Settings.ps1')
. (Join-Path $script:WTSModuleRoot 'providers\ProviderRegistry.ps1')
. (Join-Path $script:WTSModuleRoot 'providers\CmdProvider.ps1')
. (Join-Path $script:WTSModuleRoot 'ui\OverlayWindow.ps1')
. (Join-Path $script:WTSModuleRoot 'core\Engine.ps1')
. (Join-Path $script:WTSModuleRoot 'core\Cli.ps1')

# PSReadLine key handlers call back into the module; stop the UI when it unloads.
$ExecutionContext.SessionState.Module.OnRemove = { Stop-WTSUi }

Export-ModuleMember -Function `
    Enable-WTS, Disable-WTS, Switch-WTS, Invoke-WTS, Get-WTSStatus, Show-WTSAbout, `
    Show-WTSSettingsWindow, Test-WTSPopup, Test-WTSCompletion, `
    Set-WTSProviderEnabled, Get-WTSProvider, Register-WTSProvider, Unregister-WTSProvider, `
    Import-WTSSettings, Save-WTSSettings, Get-WTSTerminalTheme `
    -Alias Tog-WTS, WTS
