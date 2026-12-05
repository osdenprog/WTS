# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - command line (alias "WTS"): runs Install-WTS.ps1 (kept inside the module folder)
#   WTS --update | --uninstall | --version | --help | ...
#------------------------------------------------------------------------------
function WTS-Invoke {
    <#
    .SYNOPSIS
    WTS command line: install, update, uninstall, show the version. Alias: WTS
    .DESCRIPTION
    Passes all arguments to Install-WTS.ps1, for example:  WTS --update   WTS --version   WTS --help
    #>
    $installer = Join-Path $script:WTSModuleRoot 'Install-WTS.ps1'
    if (-not (Test-Path -LiteralPath $installer)) {
        Write-Warning 'Install-WTS.ps1 is not in the WTS folder (WTS was not installed with Install-WTS.ps1). Get it from https://github.com/osdenprog/WTS and run it directly.'
        return
    }
    $a = @($args)
    if ($a.Count -eq 0) { $a = @('--help') }
    & $installer @a
}
Set-Alias -Name WTS -Value WTS-Invoke
