# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS : Windows Terminal Smart - smart autocomplete / autosuggest popup for Windows Terminal (PowerShell, DOS, Git, etc.)
#   Import-Module WTS -DisableNameChecking ; WTS-Enable
# ("WTS" is not an approved PowerShell verb, so Import-Module warns unless -DisableNameChecking is used.)
#------------------------------------------------------------------------------
$script:WTSModuleRoot = $PSScriptRoot

. (Join-Path $script:WTSModuleRoot 'core\TerminalTheme.ps1')
. (Join-Path $script:WTSModuleRoot 'core\Settings.ps1')
. (Join-Path $script:WTSModuleRoot 'core\Usage.ps1')
. (Join-Path $script:WTSModuleRoot 'core\Perf.ps1')
. (Join-Path $script:WTSModuleRoot 'core\Catalog.ps1')
. (Join-Path $script:WTSModuleRoot 'core\WorkerJobs.ps1')
. (Join-Path $script:WTSModuleRoot 'core\Worker.ps1')
. (Join-Path $script:WTSModuleRoot 'providers\ProviderRegistry.ps1')
. (Join-Path $script:WTSModuleRoot 'providers\ToolProvider.ps1')
. (Join-Path $script:WTSModuleRoot 'core\Enrich.ps1')
. (Join-Path $script:WTSModuleRoot 'providers\CmdProvider.ps1')
. (Join-Path $script:WTSModuleRoot 'providers\FuzzyProvider.ps1')
. (Join-Path $script:WTSModuleRoot 'providers\HistoryProvider.ps1')
. (Join-Path $script:WTSModuleRoot 'providers\SnippetProvider.ps1')
. (Join-Path $script:WTSModuleRoot 'providers\WTSprovider.ps1')
. (Join-Path $script:WTSModuleRoot 'ui\OverlayWindow.ps1')
. (Join-Path $script:WTSModuleRoot 'core\Engine.ps1')
. (Join-Path $script:WTSModuleRoot 'core\Cli.ps1')

# PSReadLine key handlers call back into the module; stop the UI when it unloads.
$ExecutionContext.SessionState.Module.OnRemove = { try { Save-WTSUsage } catch { }; Stop-WTSWorker; Stop-WTSUi }

Export-ModuleMember -Function `
    WTS-Enable, WTS-Disable, WTS-Switch, WTS-Invoke, WTS-Status, WTS-About, `
    WTS-Settings, WTS-PopupTest, WTS-CompletionTest, `
    WTS-SetProviderEnabled, WTS-GetProvider, WTS-RegisterProvider, WTS-UnregisterProvider, `
    WTS-ImportSettings, WTS-SaveSettings, WTS-ExportSettings, WTS-RestoreSettings, WTS-ClearUsage, WTS-Alias, WTS-Perf, WTS-Refresh, WTS-GetTerminalTheme `
    -Alias WTS-Tog, WTS
