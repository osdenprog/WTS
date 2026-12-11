# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
@{
    RootModule            = 'WTS.psm1'
    ModuleVersion         = '1.0.1'
    GUID                  = 'b1f0c6a4-5d52-4a0e-9a6e-3c1d2f7e8a91'
    Author                = 'OSden GK init'
    Description           = 'Autosuggest popup (Ctrl+Space and while typing) for PowerShell in Windows Terminal.'
    PowerShellVersion     = '5.1'
    FunctionsToExport     = @('WTS-Enable','WTS-Disable','WTS-Switch','WTS-Invoke','WTS-Status','WTS-About','WTS-Settings',
                              'WTS-PopupTest','WTS-CompletionTest','WTS-SetProviderEnabled','WTS-GetProvider',
                              'WTS-RegisterProvider','WTS-UnregisterProvider','WTS-ImportSettings','WTS-SaveSettings','WTS-GetTerminalTheme')
    CmdletsToExport       = @()
    VariablesToExport     = @()
    AliasesToExport       = @('WTS-Tog','WTS')
}
