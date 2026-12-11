# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Background jobs. These are the slow things that used to run inside the key handler:
#   catalog    parse providers\tools\*.txt (git, npm, docker ... knowledge)
#   names      every command name (aliases, functions, cmdlets, programs) for fuzzy matching
#   history    the PSReadLine history file
#   git        branches / remotes / tags of the repository in a folder
#   paramtips  the description of every parameter of one command
#   syntax     the SYNTAX text of one command
#
# The text of this file (and core\Catalog.ps1) runs in the background worker runspace (core\Worker.ps1),
# so it must not use module state ($script:WTS ...). Results are published into the synchronized hashtable
# $Shared; the key handlers only READ it. When the worker is switched off ("performance": {"backgroundWorker": false})
# the module runs the same functions synchronously instead.
#------------------------------------------------------------------------------

function Invoke-WTSNative {
    # Runs a native program with a timeout and returns its output lines (no window, no console input).
    param([string]$Exe, [string[]]$Arguments, [string]$Cwd, [int]$TimeoutMs = 4000)
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $Exe
        $psi.Arguments = (@($Arguments | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' ')
        if ($Cwd) { $psi.WorkingDirectory = $Cwd }
        $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        $out = $p.StandardOutput.ReadToEndAsync()
        $err = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit($TimeoutMs)) { try { $p.Kill() } catch { }; return @() }
        return @(($out.Result -split "`r?`n") | Where-Object { $_ })
    } catch { return @() }
}

function Get-WTSParamTipTable {
    # parameter name (lower case, also its aliases) -> description text, for every parameter of a command
    param([string]$Name)
    $table = @{}
    try {
        $cmd = Get-Command -Name $Name -ErrorAction SilentlyContinue | Select-Object -First 1
        $guard = 0
        while ($cmd -is [System.Management.Automation.AliasInfo] -and $cmd.ResolvedCommand -and $guard -lt 4) { $cmd = $cmd.ResolvedCommand; $guard++ }
        if (-not $cmd -or -not $cmd.Parameters) { return $table }
        foreach ($pm in @($cmd.Parameters.Values)) {
            try {
                $type = $pm.ParameterType
                $tn = if ($type) { $type.Name } else { 'object' }
                $lines = New-Object System.Collections.Generic.List[string]
                $lines.Add("-$($pm.Name)  [$tn]")
                $lines.Add('')
                $mand = $false; $pos = $null; $pipe = @(); $sets = @(); $help = ''
                foreach ($attr in $pm.Attributes) {
                    if ($attr -is [System.Management.Automation.ParameterAttribute]) {
                        if ($attr.Mandatory) { $mand = $true }
                        if ($attr.Position -ge 0 -and $null -eq $pos) { $pos = $attr.Position }
                        if ($attr.ValueFromPipeline) { $pipe += 'ByValue' }
                        if ($attr.ValueFromPipelineByPropertyName) { $pipe += 'ByPropertyName' }
                        if ($attr.ParameterSetName -and $attr.ParameterSetName -ne '__AllParameterSets') { $sets += $attr.ParameterSetName }
                        if ($attr.HelpMessage -and -not $help) { $help = $attr.HelpMessage }
                    }
                }
                $lines.Add('Mandatory: ' + $(if ($mand) { 'yes' } else { 'no' }) + '    Position: ' + $(if ($null -ne $pos) { $pos } else { 'named' }) + '    Pipeline: ' + $(if ($pipe.Count) { ($pipe | Select-Object -Unique) -join ', ' } else { 'no' }))
                if ($pm.Aliases -and $pm.Aliases.Count -gt 0) { $lines.Add('Aliases: ' + (($pm.Aliases | ForEach-Object { "-$_" }) -join ', ')) }
                $vals = @()
                foreach ($attr in $pm.Attributes) { if ($attr -is [System.Management.Automation.ValidateSetAttribute]) { $vals = @($attr.ValidValues) } }
                if ($vals.Count -eq 0 -and $type) {
                    $et = $type
                    if ($et.IsArray) { $et = $et.GetElementType() }
                    if ($et.IsEnum) { $vals = @([Enum]::GetNames($et)) }
                }
                if ($vals.Count -gt 0) {
                    $shown = @($vals | Select-Object -First 40)
                    $lines.Add('Allowed values: ' + ($shown -join ', ') + $(if ($vals.Count -gt 40) { ', ...' } else { '' }))
                }
                if ($sets.Count -gt 0) { $lines.Add('Parameter sets: ' + (($sets | Select-Object -Unique) -join ', ')) }
                if ($help) { $lines.Add(''); $lines.Add($help) }
                $lines.Add('')
                $lines.Add('Command: ' + $cmd.Name)
                $text = ($lines.ToArray() -join "`n")
                $table[$pm.Name.ToLowerInvariant()] = $text
                foreach ($al in @($pm.Aliases)) { $table[([string]$al).ToLowerInvariant()] = $text }
            } catch { }
        }
    } catch { }
    return $table
}

function Find-WTSGitRoot {
    param([string]$Dir)
    $d = $Dir
    for ($i = 0; $i -lt 12 -and $d; $i++) {
        $g = [System.IO.Path]::Combine($d, '.git')
        if ([System.IO.Directory]::Exists($g) -or [System.IO.File]::Exists($g)) { return $d }
        $parent = [System.IO.Path]::GetDirectoryName($d)
        if (-not $parent -or $parent -eq $d) { break }
        $d = $parent
    }
    return ''
}

function Invoke-WTSWorkerJob {
    param($Job, $Shared)
    switch ([string]$Job.Type) {
        'catalog' {
            $Shared.Catalog = ConvertFrom-WTSToolCatalog -Dir ([string]$Job.Dir)
        }
        'names' {
            $set = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($n in @($Job.Extra)) { if ($n) { [void]$set.Add([string]$n) } }
            try {
                foreach ($c in @(Get-Command -CommandType Alias, Function, Cmdlet, Application -ErrorAction SilentlyContinue)) {
                    if ($c.Name) { [void]$set.Add([string]$c.Name) }
                }
            } catch { }
            $arr = New-Object string[] $set.Count
            $set.CopyTo($arr)
            [System.Array]::Sort($arr, [System.StringComparer]::OrdinalIgnoreCase)
            $Shared.Names = $arr
            $Shared.NameText = "`n" + ($arr -join "`n") + "`n"
        }
        'history' {
            $path = [string]$Job.Path
            if (-not $path -or -not [System.IO.File]::Exists($path)) { $Shared.History = @{ Path = $path; Stamp = [DateTime]::MinValue; Size = -1; Lines = [string[]]@() }; return }
            $fi = New-Object System.IO.FileInfo $path
            $old = $Shared.History
            if ($old -and $old.Path -eq $path -and $old.Stamp -eq $fi.LastWriteTimeUtc -and $old.Size -eq $fi.Length) { return }
            $raw = New-Object System.Collections.Generic.List[string]
            $fs = $null; $sr = $null
            try {
                $fs = New-Object System.IO.FileStream($path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete))
                $sr = New-Object System.IO.StreamReader($fs)
                while ($null -ne ($ln = $sr.ReadLine())) { $raw.Add($ln); if ($raw.Count -gt 3000) { $raw.RemoveRange(0, 1000) } }
            } catch { } finally { if ($sr) { $sr.Dispose() } elseif ($fs) { $fs.Dispose() } }
            $seen = New-Object 'System.Collections.Generic.HashSet[string]'
            $res = New-Object System.Collections.Generic.List[string]
            for ($i = $raw.Count - 1; $i -ge 0 -and $res.Count -lt 600; $i--) {
                $t = $raw[$i].Trim()
                if ($t.Length -lt 3 -or $t.EndsWith([string][char]96)) { continue }
                if ($seen.Add($t)) { $res.Add($t) }
            }
            $Shared.History = @{ Path = $path; Stamp = $fi.LastWriteTimeUtc; Size = $fi.Length; Lines = $res.ToArray() }
        }
        'git' {
            $cwd = [string]$Job.Cwd
            $root = [string]$Job.Root
            $r = @{ Cwd = $cwd; Root = $root; Stamp = [string]$Job.Stamp; Branches = [string[]]@(); Remotes = [string[]]@(); Tags = [string[]]@() }
            if ($root) {
                $br = New-Object System.Collections.Generic.List[string]
                $rm = New-Object System.Collections.Generic.List[string]
                $tg = New-Object System.Collections.Generic.List[string]
                $seenR = @{}
                $lines = Invoke-WTSNative 'git' @('for-each-ref', '--sort=-creatordate', '--format=%(refname)', 'refs/heads', 'refs/remotes', 'refs/tags') $root
                foreach ($ref in $lines) {
                    if ($ref.StartsWith('refs/heads/')) { $br.Add($ref.Substring(11)) }
                    elseif ($ref.StartsWith('refs/remotes/')) {
                        $x = $ref.Substring(13)
                        if ($x.EndsWith('/HEAD')) { continue }
                        $br.Add($x)
                        $i = $x.IndexOf('/')
                        if ($i -gt 0) { $rn = $x.Substring(0, $i); if (-not $seenR.ContainsKey($rn)) { $seenR[$rn] = $true; $rm.Add($rn) } }
                    }
                    elseif ($ref.StartsWith('refs/tags/')) { if ($tg.Count -lt 40) { $tg.Add($ref.Substring(10)) } }
                }
                $r.Branches = $br.ToArray(); $r.Remotes = $rm.ToArray(); $r.Tags = $tg.ToArray()
            }
            $Shared.Git[$cwd] = $r
        }
        'paramtips' {
            $k = ([string]$Job.Name).ToLowerInvariant()
            $Shared.ParamTips[$k] = (Get-WTSParamTipTable -Name ([string]$Job.Name))
        }
        'syntax' {
            $n = [string]$Job.Name
            $txt = ''
            try { $txt = ((Get-Command -Name $n -Syntax -ErrorAction SilentlyContinue) -join "`n").Trim() } catch { }
            if ($txt.Length -gt 1500) { $txt = $txt.Substring(0, 1500) + ' ...' }
            $Shared.Syntax[$n.ToLowerInvariant()] = $txt
        }
    }
}
