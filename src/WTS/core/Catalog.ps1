# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Tool catalog parser (providers\tools\*.txt, format in providers\tools\README.txt).
# Kept free of module state on purpose: the same text is run by the background worker (core\Worker.ps1)
# so that parsing the catalog never blocks typing.
#------------------------------------------------------------------------------

function ConvertFrom-WTSToolCatalog {
    # Parses providers\tools\*.txt. Pure function (no module state): it also runs in the background worker.
    param([string]$Dir)
    $tools = @{}
    $list = New-Object System.Collections.Generic.List[object]
    $desc = @{}
    if (Test-Path -LiteralPath $Dir) {
        foreach ($f in @(Get-ChildItem -LiteralPath $Dir -Filter '*.txt' -File)) {
            if ($f.Name -ieq 'README.txt') { continue }
            try {
                $lines = [IO.File]::ReadAllLines($f.FullName)
                if ($f.Name -ieq 'powershell.txt') {
                    foreach ($ln in $lines) {
                        $t = $ln.Trim()
                        if ($t.Length -eq 0 -or $t.StartsWith('#')) { continue }
                        $i = $t.IndexOf('|')
                        if ($i -lt 1) { continue }
                        $desc[$t.Substring(0, $i).Trim()] = $t.Substring($i + 1).Trim()
                    }
                    continue
                }
                $tool = $null; $cmd = $null
                foreach ($ln in $lines) {
                    $t = $ln.Trim()
                    if ($t.Length -eq 0 -or $t.StartsWith('#')) { continue }
                    $indented = $ln.StartsWith(' ') -or $ln.StartsWith("`t")
                    $parts = @($t -split '\|' | ForEach-Object { $_.Trim() })
                    $head = ($parts[0] -split '\s+', 2)
                    $kw = $head[0].ToLowerInvariant()
                    $arg0 = ''
                    if ($head.Count -gt 1) { $arg0 = $head[1] }
                    if ($kw -eq 'tool' -and -not $indented) {
                        $flags = ''
                        if ($parts.Count -gt 2) { $flags = $parts[2] }
                        $aliases = @()
                        $m = [regex]::Match($flags, '(?i)alias=([^\s]+)')
                        if ($m.Success) { $aliases = @($m.Groups[1].Value -split ',' | Where-Object { $_ }) }
                        $tool = [pscustomobject]@{
                            Name = $arg0; Desc = $(if ($parts.Count -gt 1) { $parts[1] } else { '' })
                            CmdOnly = [bool]($flags -match '(?i)\bcmd\b'); Aliases = $aliases; Slash = $false
                            Cmds = @{}; CmdList = (New-Object System.Collections.Generic.List[object])
                            Opts = (New-Object System.Collections.Generic.List[object]); Source = $f.Name
                        }
                        $cmd = $null
                        $tools[$arg0.ToLowerInvariant()] = $tool
                        foreach ($a in $aliases) { $tools[$a.ToLowerInvariant()] = $tool }
                        $list.Add($tool)
                    } elseif ($tool -and $kw -eq 'cmd' -and -not $indented) {
                        $cmd = [pscustomobject]@{
                            Name = $arg0; Words = @($arg0 -split '\s+'); Desc = $(if ($parts.Count -gt 1) { $parts[1] } else { '' })
                            Usage = $(if ($parts.Count -gt 2) { $parts[2] } else { '' })
                            Opts = (New-Object System.Collections.Generic.List[object])
                        }
                        $tool.Cmds[$arg0.ToLowerInvariant()] = $cmd
                        $tool.CmdList.Add($cmd)
                    } elseif ($tool -and $kw -eq 'opt') {
                        $names = @($arg0 -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
                        if ($names.Count -eq 0) { continue }
                        $o = [pscustomobject]@{ Names = $names; Desc = $(if ($parts.Count -gt 1) { $parts[1] } else { '' }) }
                        if ($names[0].StartsWith('/')) { $tool.Slash = $true }
                        if ($indented -and $cmd) { $cmd.Opts.Add($o) } else { $tool.Opts.Add($o) }
                    }
                }
            } catch { }
        }
    }
    return @{ Tools = $tools; List = $list; Desc = $desc }
}
