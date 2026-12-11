# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - CMD / DOS command provider (opt-in)
# Enable with: WTS-SetProviderEnabled -Name 'CmdCommandProvider' -Enable
# Only suggests when the cursor is on the FIRST word of a command.
#------------------------------------------------------------------------------

function Get-WTSCmdCommandList {
    @('assoc','attrib','bcdedit','call','cd','chdir','chkdsk','choice','cls','cmd','copy','date','del','dir',
      'diskpart','dism','driverquery','echo','erase','exit','expand','find','findstr','for','fsutil','ftype',
      'goto','help','icacls','if','ipconfig','md','mkdir','more','move','net','netstat','nslookup','path',
      'pause','ping','prompt','rd','ren','rename','rmdir','schtasks','set','sfc','shift','shutdown','start',
      'systeminfo','takeown','taskkill','tasklist','time','timeout','tracert','type','ver','vol','where')
}

function Get-WTSCMDCompletions {
    [CmdletBinding()] param([string]$Line, [int]$Cursor)
    $out = @()
    if ($Cursor -lt 0 -or $Cursor -gt $Line.Length) { return $out }
    $seg = $Line.Substring(0, $Cursor)
    if ($seg -match '[\s|&;()]') { return $out }     # only the first word
    if ($seg.Length -eq 0) { return $out }
    foreach ($cmd in (Get-WTSCmdCommandList)) {
        if ($cmd.StartsWith($seg, [System.StringComparison]::OrdinalIgnoreCase)) {
            $tip = "CMD command: $cmd"
            try {
                $ti = Get-WTSToolInfo $cmd
                if ($ti -and $ti.Desc) { $tip = "$cmd  (CMD command)`n`n$($ti.Desc)`n`nType '$cmd ' and WTS lists its switches." }
            } catch { }
            $out += [pscustomobject]@{
                Display = $cmd; InsertText = $cmd; ReplacementIndex = 0; ReplacementLength = $seg.Length
                Tooltip = $tip; Kind = 'Command'; Score = 0.9; Provider = 'CmdCommandProvider'
            }
        }
    }
    return $out
}

[void](WTS-RegisterProvider -Name 'CmdCommandProvider' -GetCompletions {
    param($line, $cursor)
    Get-WTSCMDCompletions -Line $line -Cursor $cursor
})
