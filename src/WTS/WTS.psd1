# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
@{
    RootModule            = 'WTS.psm1'
    ModuleVersion         = '1.0.2'
    GUID                  = 'b1f0c6a4-5d52-4a0e-9a6e-3c1d2f7e8a91'
    Author                = 'OSden GK init'
    Description           = 'WTS : Windows Terminal Smart. Smart Autocomplete / Autocomplete for Terminal (WT), PowerShell, DOS, Git, etc.: an autosuggest popup (Ctrl+Space and while typing) for PowerShell in Windows Terminal.'
    PowerShellVersion     = '5.1'
    FunctionsToExport     = @('WTS-Enable','WTS-Disable','WTS-Switch','WTS-Invoke','WTS-Status','WTS-About','WTS-Settings',
                              'WTS-PopupTest','WTS-CompletionTest','WTS-SetProviderEnabled','WTS-GetProvider',
                              'WTS-RegisterProvider','WTS-UnregisterProvider','WTS-ImportSettings','WTS-SaveSettings','WTS-ExportSettings','WTS-RestoreSettings','WTS-ClearUsage','WTS-Alias','WTS-Perf','WTS-Refresh','WTS-GetTerminalTheme')
    CmdletsToExport       = @()
    VariablesToExport     = @()
    AliasesToExport       = @('WTS-Tog','WTS')
    PrivateData           = @{
        PSData = @{
            Tags       = @('WTS','WindowsTerminal','WindowsTerminalSmart','Terminal','Autocomplete','Autosuggest','IntelliSense','PowerShell','PSReadLine','CMD','DOS','Git','Docker','Kubernetes','npm','winget','dotnet','Smart')
            ProjectUri = 'https://github.com/osdenprog/WTS'
        }
    }
}
