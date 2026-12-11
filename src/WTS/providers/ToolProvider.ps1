# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Tool provider (on by default): commands, sub-commands and options with descriptions for
# external tools (git, npm, docker, kubectl, winget, dotnet, gh, pip, CMD commands, Windows tools ...).
#
# The knowledge lives in plain text files in providers\tools\*.txt (see providers\tools\README.txt for the
# format), so a tool can be added without touching code. providers\tools\powershell.txt holds one-line
# descriptions of PowerShell cmdlets (used for the alias and command help in the popup).
#
# Also dynamic values: git branches / tags / remotes (only inside a git repository) and npm scripts
# (from the nearest package.json).
# Turn it off with:  WTS-SetProviderEnabled -Name 'ToolProvider' -Disable
#------------------------------------------------------------------------------

$script:WTSTools = $null            # lower-case tool name or alias -> tool object
$script:WTSToolList = $null         # every tool once
$script:WTSCmdletDesc = $null       # cmdlet name -> description
$script:WTSGitCheck = [DateTime]::MinValue
$script:WTSNpmCache = @{ Cwd = ''; Stamp = [DateTime]::MinValue; Scripts = @{} }

function Import-WTSToolCatalog {
    # Picks up the catalog parsed by the background worker (core\WorkerJobs.ps1). Never parses on the key path:
    # until the worker has finished, the tool provider simply has nothing to say.
    if ($script:WTSTools) { return }
    $sh = $script:WTS.Shared
    if ($sh -and $sh.Catalog) {
        $script:WTSTools = $sh.Catalog.Tools
        $script:WTSToolList = $sh.Catalog.List
        $script:WTSCmdletDesc = $sh.Catalog.Desc
    }
}

function Get-WTSToolInfo {
    # The catalog entry of a tool (or $null). Used by the CMD provider for descriptions.
    param([string]$Name)
    Import-WTSToolCatalog
    if (-not $script:WTSTools) { return $null }
    $k = ([string]$Name).Trim([char[]]@([char]34, [char]39)).ToLowerInvariant()
    if ($k.EndsWith('.exe')) { $k = $k.Substring(0, $k.Length - 4) }
    return $script:WTSTools[$k]
}

function Get-WTSCmdletDescription {
    param([string]$Name)
    Import-WTSToolCatalog
    if ($script:WTSCmdletDesc -and $script:WTSCmdletDesc.ContainsKey($Name)) { return [string]$script:WTSCmdletDesc[$Name] }
    return ''
}

#------------------------------------------------------------------------------
# Dynamic values
#------------------------------------------------------------------------------
$script:WTSGitRoots = @{}       # folder -> repository root ('' = not in a repository), found once per folder

function Get-WTSGitRoot {
    param([string]$Dir)
    if (-not $Dir) { return '' }
    $r = $script:WTSGitRoots[$Dir]
    if ($null -eq $r) {
        $r = Find-WTSGitRoot $Dir
        if ($script:WTSGitRoots.Count -gt 200) { $script:WTSGitRoots = @{} }
        $script:WTSGitRoots[$Dir] = $r
    }
    return $r
}

function Get-WTSGitStamp {
    # Cheap change detector for a repository: modification times of HEAD, packed-refs and the ref folders.
    param([string]$Root)
    $g = [System.IO.Path]::Combine($Root, '.git')
    if (-not [System.IO.Directory]::Exists($g)) { return 'file' }
    $t = 0L
    foreach ($rel in @('HEAD', 'packed-refs', 'refs\heads', 'refs\remotes', 'refs\tags')) {
        $p = [System.IO.Path]::Combine($g, $rel)
        try { $t += [System.IO.File]::GetLastWriteTimeUtc($p).Ticks } catch { }
    }
    return [string]$t
}

function Get-WTSGitInfo {
    # Branches, remotes and tags of the repository in the folder. Reads what the worker found last; when the
    # repository changed (checked at most every 2 seconds) a refresh is queued and the old values are used meanwhile.
    param([string]$Cwd, [switch]$Force)
    $empty = @{ Cwd = $Cwd; Root = ''; Branches = @(); Remotes = @(); Tags = @() }
    $root = Get-WTSGitRoot $Cwd
    if (-not $root) { return $empty }
    $sh = $script:WTS.Shared
    $c = $null
    if ($sh) { $c = $sh.Git[$Cwd] }
    $now = [DateTime]::UtcNow
    if ($Force -or -not $c -or ($now - $script:WTSGitCheck).TotalSeconds -ge 2) {
        $script:WTSGitCheck = $now
        $stamp = Get-WTSGitStamp $root
        if ($Force -or -not $c -or $c.Stamp -ne $stamp) {
            [void](Send-WTSJob 'git' ($Cwd + '|' + $stamp) @{ Cwd = $Cwd; Root = $root; Stamp = $stamp } $(if ($Force) { 0 } else { 6 }))
            if ($sh) { $c = $sh.Git[$Cwd] }
        }
    }
    if ($c) { return $c }
    return $empty
}

function Get-WTSNpmScripts {
    # name -> command from the nearest package.json (cached per folder for 5 seconds)
    param([string]$Cwd)
    $nc = $script:WTSNpmCache
    if ($nc.Cwd -eq $Cwd -and ([DateTime]::UtcNow - $nc.Stamp).TotalSeconds -lt 5) { return $nc.Scripts }
    $r = @{}
    $d = $Cwd
    for ($i = 0; $i -lt 8 -and $d; $i++) {
        $pj = [System.IO.Path]::Combine($d, 'package.json')
        if ([System.IO.File]::Exists($pj)) {
            try {
                $j = [System.IO.File]::ReadAllText($pj) | ConvertFrom-Json -ErrorAction Stop
                if ($j.scripts) { foreach ($p in $j.scripts.PSObject.Properties) { $r[$p.Name] = [string]$p.Value } }
            } catch { }
            break
        }
        $parent = [System.IO.Path]::GetDirectoryName($d)
        if (-not $parent -or $parent -eq $d) { break }
        $d = $parent
    }
    $nc.Cwd = $Cwd; $nc.Stamp = [DateTime]::UtcNow; $nc.Scripts = $r
    return $r
}

#------------------------------------------------------------------------------
# Completion
#------------------------------------------------------------------------------
function New-WTSToolItem {
    param([string]$Display, [string]$Insert, [int]$Index, [int]$Length, [string]$Tip, [string]$Kind, [double]$Score)
    [pscustomobject]@{
        Display = $Display; InsertText = $Insert; ReplacementIndex = $Index; ReplacementLength = $Length
        Tooltip = $Tip; Kind = $Kind; Score = $Score; Provider = 'ToolProvider'
    }
}

function Get-WTSToolCompletions {
    [CmdletBinding()] param([string]$Line, [int]$Cursor)
    $out = @()
    if ($null -eq $Line -or $Cursor -lt 1 -or $Cursor -gt $Line.Length) { return $out }
    Import-WTSToolCatalog
    if (-not $script:WTSTools) { return $out }       # the worker has not finished the catalog yet
    $seg = $Line.Substring(0, $Cursor)
    $cmp = [System.StringComparison]::OrdinalIgnoreCase

    # The statement the cursor is in
    $m = [regex]::Match($seg, '(?:^|[|;&({])\s*([^|;&({]*)$')
    if (-not $m.Success) { return $out }
    $stmt = $m.Groups[1].Value
    $endsWithSpace = ($stmt.Length -gt 0 -and [char]::IsWhiteSpace($stmt[$stmt.Length - 1]))
    $tokens = @($stmt -split '\s+' | Where-Object { $_ -ne '' } | ForEach-Object { $_.Trim([char[]]@([char]34, [char]39)) })
    $word = ''
    $typed = @($tokens)
    if (-not $endsWithSpace -and $tokens.Count -gt 0) {
        $word = $tokens[$tokens.Count - 1]
        $typed = @($tokens | Select-Object -First ($tokens.Count - 1))
    }
    $start = $seg.Length - $word.Length

    # "cmd /c dir ..." : the CMD built-ins are active after the prefix
    $cmdMode = $false
    if ($typed.Count -ge 2 -and $typed[0] -imatch '^cmd(\.exe)?$' -and $typed[1] -imatch '^/[ck]$') {
        $typed = @($typed | Select-Object -Skip 2); $cmdMode = $true
    } elseif ($typed.Count -eq 2 -and $typed[0] -imatch '^cmd(\.exe)?$' -and $typed[1] -imatch '^/[ck]$') {
        $typed = @(); $cmdMode = $true
    }
    $cmdProviderOn = $false
    try { foreach ($pp in $script:WTSProviders) { if ($pp.Name -eq 'CmdCommandProvider' -and $pp.Mode -eq 'auto') { $cmdProviderOn = $true; break } } } catch { }

    # 1) the tool name itself
    if ($typed.Count -eq 0) {
        if ($word.Length -lt 2) { return $out }
        $seen = @{}
        foreach ($tool in $script:WTSToolList) {
            if ($tool.CmdOnly -and -not ($cmdMode -or $cmdProviderOn)) { continue }
            foreach ($n in (@($tool.Name) + @($tool.Aliases))) {
                if ($n.StartsWith($word, $cmp) -and -not $seen.ContainsKey($n)) {
                    $seen[$n] = $true
                    $names = @($tool.CmdList | Select-Object -First 14 | ForEach-Object { $_.Words[0] } | Select-Object -Unique)
                    $tip = $tool.Name + "`n`n" + $tool.Desc
                    if ($names.Count -gt 0) { $tip += "`n`nCOMMANDS`n  " + ($names -join ', ') + $(if ($tool.CmdList.Count -gt 14) { ', ...' } else { '' }) + "`n`nType a space and press Ctrl+Space to list them." }
                    if ($tool.Name -eq 'git' -and $script:WTS.Cwd) { [void](Get-WTSGitInfo $script:WTS.Cwd) }     # warm the refs while 'git' is typed
                    $out += New-WTSToolItem $n $n $start $word.Length $tip 'Command' 1.25
                }
            }
        }
        return $out
    }

    # 2) arguments of a known tool
    $tool = $null
    $k = $typed[0].ToLowerInvariant()
    if ($k.EndsWith('.exe')) { $k = $k.Substring(0, $k.Length - 4) }
    if ($script:WTSTools.ContainsKey($k)) { $tool = $script:WTSTools[$k] }
    if (-not $tool) { return $out }
    if ($tool.CmdOnly -and -not ($cmdMode -or $cmdProviderOn)) { return $out }
    $argsTyped = @($typed | Select-Object -Skip 1)
    $isOpt = { param($x) ($x.StartsWith('-') -or ($tool.Slash -and $x.StartsWith('/') -and $x.Length -le 40 -and -not $x.Substring(1).Contains('/'))) }
    $nonOpt = @($argsTyped | Where-Object { -not (& $isOpt $_) })

    # the longest command that matches the typed words (commands can have several words: "container ls")
    $cur = $null; $curN = 0
    for ($n = [Math]::Min(3, $nonOpt.Count); $n -ge 1; $n--) {
        $key = (($nonOpt | Select-Object -First $n) -join ' ').ToLowerInvariant()
        if ($tool.Cmds.ContainsKey($key)) { $cur = $tool.Cmds[$key]; $curN = $n; break }
    }
    $extra = $nonOpt.Count - $curN          # positional words after the command

    # options
    if ($word.Length -gt 0 -and (& $isOpt $word)) {
        $pool = New-Object System.Collections.Generic.List[object]
        if ($cur) { foreach ($o in $cur.Opts) { $pool.Add($o) } }
        foreach ($o in $tool.Opts) { $pool.Add($o) }
        $seen = @{}
        foreach ($o in $pool) {
            foreach ($nm in $o.Names) {
                $ins = ($nm -split '\s+')[0]
                if ($ins.StartsWith($word, $cmp) -and -not $seen.ContainsKey($ins)) {
                    $seen[$ins] = $true
                    $tip = $nm + "`n`n" + $o.Desc
                    if ($o.Names.Count -gt 1) { $tip += "`n`nSame as: " + (($o.Names | Where-Object { $_ -ne $nm }) -join ', ') }
                    if ($cur -and $cur.Usage) { $tip += "`n`nUSAGE`n  " + $cur.Usage }
                    $out += New-WTSToolItem $nm $ins $start $word.Length $tip 'Parameter' 1.2
                }
            }
        }
        return $out
    }

    # dynamic values: git refs, npm scripts
    if ($cur -and $extra -ge 0) {
        $cwd = $script:WTS.Cwd
        $name = $tool.Name.ToLowerInvariant()
        if ($name -eq 'git') {
            $cn = $cur.Name.ToLowerInvariant()
            $values = $null; $vkind = 'Branch'
            if (@('push', 'pull', 'fetch') -contains $cn) {
                $g = Get-WTSGitInfo $cwd
                if ($extra -eq 0) { $values = @($g.Remotes | ForEach-Object { [pscustomobject]@{ N = $_; T = "Remote $_" } }); $vkind = 'Value' }
                elseif ($extra -eq 1) { $values = @($g.Branches | Where-Object { $_ -notmatch '/' } | ForEach-Object { [pscustomobject]@{ N = $_; T = "Branch $_" } }) }
            } elseif (@('checkout', 'switch', 'merge', 'rebase', 'branch', 'diff', 'log', 'show', 'cherry-pick', 'reset', 'revert', 'tag', 'restore', 'bisect', 'worktree') -contains $cn) {
                $g = Get-WTSGitInfo $cwd
                $values = @($g.Branches | ForEach-Object { [pscustomobject]@{ N = $_; T = "Branch $_" } }) + @($g.Tags | ForEach-Object { [pscustomobject]@{ N = $_; T = "Tag $_" } })
            }
            if ($values) {
                $c = 0
                foreach ($v in $values) {
                    if ($c -ge 60) { break }
                    if ($word.Length -eq 0 -or $v.N.StartsWith($word, $cmp)) {
                        $out += New-WTSToolItem $v.N $v.N $start $word.Length ($v.T + "`n`ngit " + $cur.Name + ' ' + $v.N) $vkind 1.1
                        $c++
                    }
                }
            }
        } elseif ($name -eq 'npm' -and (@('run', 'run-script') -contains $cur.Name.ToLowerInvariant()) -and $extra -eq 0) {
            $sc = Get-WTSNpmScripts $cwd
            foreach ($sn in ($sc.Keys | Sort-Object)) {
                if ($word.Length -eq 0 -or $sn.StartsWith($word, $cmp)) {
                    $out += New-WTSToolItem $sn $sn $start $word.Length ("npm script " + $sn + "`n`n" + $sc[$sn]) 'Value' 1.2
                }
            }
        }
    }

    # sub-commands: the next word of every command that starts with the typed words
    if ($extra -le 0) {
        $prefix = @($nonOpt | Select-Object -First $(if ($cur) { $curN } else { $nonOpt.Count }))
        $seenSub = @{}
        foreach ($c2 in $tool.CmdList) {
            $w = $c2.Words
            if ($w.Count -le $prefix.Count) { continue }
            $ok = $true
            for ($i = 0; $i -lt $prefix.Count; $i++) { if ($w[$i] -ine $prefix[$i]) { $ok = $false; break } }
            if (-not $ok) { continue }
            $next = $w[$prefix.Count]
            if ($seenSub.ContainsKey($next)) { continue }
            if ($word.Length -eq 0 -or $next.StartsWith($word, $cmp)) {
                $seenSub[$next] = $true
                $fk = ((@($w | Select-Object -First ($prefix.Count + 1))) -join ' ').ToLowerInvariant()
                $full = $tool.Cmds[$fk]
                $dsc = $c2.Desc; $usg = $c2.Usage
                if ($full) { $dsc = $full.Desc; $usg = $full.Usage }
                $tip = $tool.Name + ' ' + (($w | Select-Object -First ($prefix.Count + 1)) -join ' ') + "`n`n" + $dsc
                if ($usg) { $tip += "`n`nUSAGE`n  " + $usg }
                $out += New-WTSToolItem $next $next $start $word.Length $tip 'Command' 1.2
            }
        }
        # Ctrl+Space right after a complete command: show its options
        if ($seenSub.Count -eq 0 -and $word.Length -eq 0 -and $cur) {
            $seenO = @{}
            foreach ($o in (@($cur.Opts) + @($tool.Opts))) {
                foreach ($nm in $o.Names) {
                    $ins = ($nm -split '\s+')[0]
                    if (-not $seenO.ContainsKey($ins)) {
                        $seenO[$ins] = $true
                        $out += New-WTSToolItem $nm $ins $start 0 ($nm + "`n`n" + $o.Desc) 'Parameter' 1.1
                    }
                }
            }
        }
    }
    return $out
}

[void](WTS-RegisterProvider -Name 'ToolProvider' -Enable -GetCompletions {
    param($line, $cursor)
    Get-WTSToolCompletions -Line $line -Cursor $cursor
})
