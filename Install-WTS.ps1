# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE.
#
# Install-WTS.ps1 - install, update or remove WTS (autosuggest popup for PowerShell in Windows Terminal).
#
#   Install-WTS.ps1 [options]          from a clone / release folder / downloaded file
#   WTS [options]                      the short alias, available once WTS is installed
#   irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install-WTS.ps1 | iex
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install-WTS.ps1))) --update
#
# Run with --help for all options. With no option:
#   - run from a file (.\Install-WTS.ps1, or WTS): shows the help; nothing is installed unless you give --install
#   - run through "irm ... | iex": installs WTS (or updates it when it is already installed)
# Options can be written --update, -update or /update (PowerShell style -Update, -Help, -Version also work).
# With "irm ... | iex" you cannot pass options; set them first:  $env:WTS_ARGS = '--profile'
#
# --update compares every installed file with GitHub (GitHub wins), reinstalls from scratch when anything differs
# and lists the updated / new / deleted files. Old leftovers (old module names, old Install.ps1) are removed.
#
# (The Windows .exe installer is built from installer\NSIS.)

function Invoke-WTSInstaller {
    param([string[]]$Argv, [bool]$FromFile = $false)

    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

    $ver     = '1.0.1'
    $repo    = 'osdenprog/WTS'
    $logFile = Join-Path ([IO.Path]::GetTempPath()) 'WTS-install.log'
    $docs    = [Environment]::GetFolderPath('MyDocuments')
    $utf8    = New-Object System.Text.UTF8Encoding($false)
    $markBegin = '# >>> WTS >>>'
    $markEnd   = '# <<< WTS <<<'
    # Matches the WTS block of this and of older versions (and the older project names).
    $blockRx   = '(?s)\r?\n?# >>> (?:WTS|WTautoS|WTAutosuggest) >>>.*?# <<< (?:WTS|WTautoS|WTAutosuggest) <<<[ \t]*\r?\n?'

    $opt = @{ Action = 'auto'; Profile = $false; Ref = 'main'; Force = $false; Quiet = $false; NoProgress = $false; Purge = $false; RefSet = $false }
    $st  = @{ BarOpen = $false; LastPct = -100; Interactive = $false; Tmp = $null; Label = ''; LastLen = 0; BPct = 0.0; BLabel = ''; BNote = ''; Report = (New-Object System.Collections.Generic.List[object]); Legacy = (New-Object System.Collections.Generic.List[string]) }
    try { $st.Interactive = (-not [Console]::IsOutputRedirected) -and ($Host.Name -eq 'ConsoleHost') } catch { }

    # ---------------------------------------------------------------- output helpers
    function Close-Bar {
        if ($st.BarOpen) { Write-Host ''; $st.BarOpen = $false }
    }
    function Show-Bar {
        # Modern bar, like Julia's package manager:   Updating     [thin line, blue + gray]  38.2 %  note
        $max = 78
        try { $max = [Math]::Max(40, [Math]::Min(120, $Host.UI.RawUI.WindowSize.Width - 1)) } catch { }
        $p = [double]$st.BPct
        $pctTxt = ' {0,5:N1} %' -f $p
        $room = $max - 2 - 12 - 1 - $pctTxt.Length - 2
        $w = [Math]::Max(10, [Math]::Min(40, $room - 16))
        $n = [int][Math]::Floor($w * $p / 100)
        $noteMax = $room - $w
        $note = [string]$st.BNote
        if ($noteMax -lt 4) { $note = '' } elseif ($note.Length -gt $noteMax) { $note = $note.Substring(0, $noteMax) }
        $ch = [string][char]0x2501
        $len = 2 + 12 + 1 + $w + $pctTxt.Length + $(if ($note) { 2 + $note.Length } else { 0 })
        Write-Host "`r  " -NoNewline
        Write-Host ([string]$st.BLabel).PadRight(12) -NoNewline -ForegroundColor Green
        Write-Host ' ' -NoNewline
        Write-Host ($ch * $n) -NoNewline -ForegroundColor Cyan
        Write-Host ($ch * ($w - $n)) -NoNewline -ForegroundColor DarkGray
        Write-Host $pctTxt -NoNewline -ForegroundColor White
        if ($note) { Write-Host ('  ' + $note) -NoNewline -ForegroundColor DarkGray }
        if ($st.LastLen -gt $len) { Write-Host (' ' * ($st.LastLen - $len)) -NoNewline }
        $st.LastLen = $len
        $st.BarOpen = $true
    }
    function Write-Log {
        param([string]$Level, [string]$Msg)
        try { Add-Content -LiteralPath $logFile -Value ('{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Msg) -Encoding UTF8 } catch { }
        if ($opt.Quiet -and $Level -ne 'ERROR') { return }
        # One bar at the bottom: wipe it, print the log line above it, draw the bar again.
        $redraw = $false
        if ($st.BarOpen) {
            $redraw = $true
            Write-Host ("`r" + (' ' * $st.LastLen) + "`r") -NoNewline
        }
        $color = 'Gray'
        if ($Level -eq 'INFO') { $color = 'Cyan' } elseif ($Level -eq 'OK') { $color = 'Green' } elseif ($Level -eq 'WARN') { $color = 'Yellow' } elseif ($Level -eq 'ERROR') { $color = 'Red' } elseif ($Level -eq 'UPD') { $color = 'Yellow' } elseif ($Level -eq 'NEW') { $color = 'Green' } elseif ($Level -eq 'DEL') { $color = 'Red' }
        Write-Host ('  [{0}] {1}' -f $Level.PadRight(5), $Msg) -ForegroundColor $color
        if ($redraw) { Show-Bar }
    }
    function Write-Bar {
        param([double]$Pct, [string]$Label, [string]$Note = '')
        if ($opt.Quiet -or $opt.NoProgress) { return }
        if ($st.Label) { $Label = $st.Label }          # one overall bar: the label stays, the note shows the step
        $p = [Math]::Max(0.0, [Math]::Min(100.0, $Pct))
        $st.BPct = $p; $st.BLabel = $Label; $st.BNote = $Note
        if ($st.Interactive) {
            Show-Bar
            if ($p -ge 100) { Close-Bar }
        } elseif ($p -ge $st.LastPct + 25 -or $p -ge 100) {
            $st.LastPct = $p
            Write-Host ('  {0,-12} {1,5:N1} %  {2}' -f $Label, $p, $Note)
        }
    }

    # ---------------------------------------------------------------- argument parsing
    $i = 0
    $bad = $null
    while ($i -lt $Argv.Count) {
        $a = [string]$Argv[$i]; $i++
        $k = $a.Trim().ToLowerInvariant()
        $val = $null
        $eq = [regex]::Match($a.Trim(), '^(--?|/)([A-Za-z?-]+)=(.*)$')
        if ($eq.Success) { $k = ($eq.Groups[1].Value + $eq.Groups[2].Value).ToLowerInvariant(); $val = $eq.Groups[3].Value }
        if     ($k -match '^(--?|/)?(update|upgrade)$')            { $opt.Action = 'update' }
        elseif ($k -match '^(--?|/)?(install|reinstall)$')         { $opt.Action = 'install' }
        elseif ($k -match '^(--?|/)?(uninstall|remove)$')          { $opt.Action = 'uninstall' }
        elseif ($k -match '^((--?|/)(h|\?)|(--?|/)?help)$')                 { $opt.Action = 'help' }
        elseif ($k -match '^((--?|/)v|(--?|/)?version)$')                 { $opt.Action = 'version' }
        elseif ($k -match '^(--?|/)profile$')                     { $opt.Profile = $true }
        elseif ($k -match '^(--?|/)force$')                       { $opt.Force = $true }
        elseif ($k -match '^(--?|/)(quiet|q)$')                   { $opt.Quiet = $true }
        elseif ($k -match '^(--?|/)(no-progress|noprogress)$')    { $opt.NoProgress = $true }
        elseif ($k -match '^(--?|/)purge$')                       { $opt.Purge = $true }
        elseif ($k -match '^(--?|/)ref$') {
            if ($null -eq $val) { if ($i -lt $Argv.Count) { $val = [string]$Argv[$i]; $i++ } }
            if ([string]::IsNullOrWhiteSpace($val)) { $bad = "option '$a' needs a value (a branch, tag or commit)" } else { $opt.Ref = $val.Trim(); $opt.RefSet = $true }
        }
        else { $bad = "unknown option '$a'" }
        if ($bad) { break }
    }

    # Run from a file with no action option: show the help (install only with --install). Through irm | iex: install/update.
    if ($opt.Action -eq 'auto' -and $FromFile) { $opt.Action = 'help' }

    $helpText = @"

WTS installer $ver - install, update or remove WTS
(autosuggest popup for PowerShell in Windows Terminal)
Original idea and base code by OSden GK init. https://github.com/$repo

USAGE
  Install-WTS.ps1 [options]
  WTS [options]                        short alias, available after WTS is installed
  irm https://raw.githubusercontent.com/$repo/main/Install-WTS.ps1 | iex
  & ([scriptblock]::Create((irm https://raw.githubusercontent.com/$repo/main/Install-WTS.ps1))) [options]

  With no option: this help when run as a file (nothing is installed unless you give --install);
  installs WTS (or updates it when already installed) when run through  irm ... | iex

OPTIONS
  --update            Sync the installed WTS with GitHub. Downloads the current files and compares EVERY
                      file (not only the version number, so changes published under the same version
                      count too). Differences are installed from scratch: the old copy is deleted
                      completely, so files left over from older versions disappear. At the end it lists
                      what was updated (UPD), added (NEW) and deleted (DEL). Does nothing when all
                      files are already identical.
  --install           Install (or reinstall): old files are removed first, then WTS is installed.
                      Uses the files next to this script when present, otherwise downloads from GitHub.
  --uninstall         Remove WTS: module files and the profile block. Your settings are kept.
  --purge             Together with --uninstall: also delete the settings in %APPDATA%\WTS.
  --profile           Enable WTS in every PowerShell tab (adds a marked block to your profile).
  --ref <name>        Use this GitHub branch, tag or commit (default: main), e.g. --ref v1.0.1
                      (with --install it downloads that version instead of using local files)
  --force             Reinstall even when all files are already identical to GitHub.
  --quiet             Print errors only.
  --no-progress       Do not draw the progress bar.
  -V, --version       Show the installed version.
  -h, --help          Show this help.

EXAMPLES
  WTS --update                 update to the newest version
  WTS --version                show the installed version
  WTS --uninstall --purge      remove WTS and its settings
  Install-WTS.ps1 --profile    install and enable WTS in every tab
  `$env:WTS_ARGS = '--profile'; irm https://raw.githubusercontent.com/$repo/main/Install-WTS.ps1 | iex

NOTES
  Options may be written --name, -name or /name; -Update, -Help and -Version also work.
  Installs for the current user only (no administrator rights): Documents\PowerShell\Modules\WTS
  (Windows PowerShell 5.1: Documents\WindowsPowerShell\Modules\WTS). Open a NEW terminal tab afterwards.
  Every install/update also removes leftovers of old versions (old module names WTautoS/WTAutosuggest,
  an old Install.ps1) and rewrites an existing WTS startup block in your profile to the current text
  (Import-Module WTS -DisableNameChecking).
  Log file: $logFile
  Exit codes: 0 = ok, 1 = error, 2 = bad option.
  Manual: docs\MANUAL.md   License: LICENSE (noncommercial; commercial use needs a license)
"@

    if ($bad) {
        Write-Host ''
        Write-Host "  [ERROR] $bad" -ForegroundColor Red
        Write-Host "          Run with --help to see the options." -ForegroundColor Gray
        $global:LASTEXITCODE = 2
        return
    }
    if ($opt.Action -eq 'help') { Write-Host $helpText; $global:LASTEXITCODE = 0; return }

    # ---------------------------------------------------------------- helpers
    function Read-ModuleVersion {
        param([string]$Psd1)
        try {
            $m = [regex]::Match((Get-Content -LiteralPath $Psd1 -Raw), "ModuleVersion\s*=\s*'([^']+)'")
            if ($m.Success) { return $m.Groups[1].Value }
        } catch { }
        return $null
    }
    function Get-ModuleTargets {
        # Module folders where WTS is installed; if none, the default for the running PowerShell.
        $paths = @((Join-Path $docs 'PowerShell\Modules\WTS'), (Join-Path $docs 'WindowsPowerShell\Modules\WTS'))
        $found = @($paths | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'WTS.psd1') })
        if ($found.Count -gt 0) { return $found }
        if ($PSVersionTable.PSEdition -eq 'Desktop') { return @($paths[1]) }
        return @($paths[0])
    }
    function Get-Installs {
        $list = @()
        foreach ($p in @((Join-Path $docs 'PowerShell\Modules\WTS'), (Join-Path $docs 'WindowsPowerShell\Modules\WTS'))) {
            $psd1 = Join-Path $p 'WTS.psd1'
            if (Test-Path -LiteralPath $psd1) { $list += [pscustomobject]@{ Kind = 'module'; Path = $p; Version = (Read-ModuleVersion $psd1) } }
        }
        try {
            $reg = 'HKCU:\Software\WTS'
            if (Test-Path -LiteralPath $reg) {
                $rp = Get-ItemProperty -LiteralPath $reg
                if ($rp.InstallDir -and (Test-Path -LiteralPath $rp.InstallDir)) {
                    $list += [pscustomobject]@{ Kind = 'installer'; Path = [string]$rp.InstallDir; Version = [string]$rp.Version }
                }
            }
        } catch { }
        return $list
    }
    function Compare-Ver {
        param([string]$A, [string]$B)
        try { return ([version]$A).CompareTo([version]$B) } catch { return [string]::Compare($A, $B) }
    }
    function Save-Download {
        param([string]$Url, [string]$Dest, [int]$From, [int]$To)
        Add-Type -AssemblyName System.Net.Http
        $client = New-Object System.Net.Http.HttpClient
        $client.Timeout = [TimeSpan]::FromMinutes(5)
        [void]$client.DefaultRequestHeaders.UserAgent.ParseAdd("Install-WTS/$ver")
        $out = $null; $in = $null
        try {
            $resp = $client.GetAsync($Url, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
            if (-not $resp.IsSuccessStatusCode) { throw "download failed: HTTP $([int]$resp.StatusCode) for $Url (check --ref)" }
            $total = $resp.Content.Headers.ContentLength
            $in = $resp.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
            $out = [IO.File]::Create($Dest)
            $buf = New-Object byte[] 65536
            $read = 0L
            while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                $out.Write($buf, 0, $n)
                $read += $n
                if ($total -and $total -gt 0) { $frac = [Math]::Min(1.0, $read / [double]$total) }
                else { $frac = 1.0 - (1.0 / (1.0 + ($read / 1048576.0))) }     # size unknown: asymptotic
                Write-Bar ($From + (($To - $From) * $frac)) 'Updating' ('downloading {0:N1} MB' -f ($read / 1048576.0))
            }
        } finally {
            if ($out) { $out.Dispose() }
            if ($in) { $in.Dispose() }
            $client.Dispose()
        }
    }
    function Expand-Zip {
        param([string]$Zip, [string]$Dest, [int]$From, [int]$To)
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $root = [IO.Path]::GetFullPath($Dest).TrimEnd('\') + '\'
        $za = [IO.Compression.ZipFile]::OpenRead($Zip)
        try {
            $count = [Math]::Max(1, $za.Entries.Count)
            $k = 0
            foreach ($e in $za.Entries) {
                $k++
                $rel = $e.FullName.Replace('/', '\')
                if (-not $rel.EndsWith('\')) {
                    $target = [IO.Path]::GetFullPath((Join-Path $Dest $rel))
                    if ($target.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {          # zip-slip guard
                        [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target))
                        [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $target, $true)
                    }
                }
                Write-Bar ($From + (($To - $From) * $k / $count)) 'Updating' "extracting $k/$count files"
            }
        } finally { $za.Dispose() }
    }
    function Find-LocalSource {
        # A clone (src\WTS) or a release folder (WTS) next to this script.
        $root = $null
        try { if ($PSScriptRoot) { $root = $PSScriptRoot } } catch { }
        if (-not $root) { return $null }
        foreach ($rel in @('src\WTS', 'WTS')) {
            $c = Join-Path $root $rel
            if (Test-Path -LiteralPath (Join-Path $c 'WTS.psd1')) { return $c }
        }
        return $null
    }
    function Find-ScriptCopy {
        param([string]$ModuleSrc)
        $p1 = Split-Path -Parent $ModuleSrc
        $p2 = Split-Path -Parent $p1
        foreach ($d in @($p1, $p2)) {
            if (-not $d) { continue }
            $f = Join-Path $d 'Install-WTS.ps1'
            if (Test-Path -LiteralPath $f) { return $f }
        }
        return $null
    }
    function Get-FileSig {
        # SHA-256 of a file; text files are compared without carriage returns so CRLF/LF copies match.
        param([string]$Path)
        $ext = [IO.Path]::GetExtension($Path).ToLowerInvariant()
        $bytes = [IO.File]::ReadAllBytes($Path)
        if (@('.ps1', '.psm1', '.psd1', '.json', '.md', '.txt', '.xml', '.yml', '.bat', '.nsi') -contains $ext) {
            $bytes = [Text.Encoding]::UTF8.GetBytes(([Text.Encoding]::UTF8.GetString($bytes)).Replace("`r", ''))
        }
        $sha = [Security.Cryptography.SHA256]::Create()
        try { return [BitConverter]::ToString($sha.ComputeHash($bytes)) } finally { $sha.Dispose() }
    }
    function Get-Manifest {
        # relative path -> signature, for every file under $Root (plus Install-WTS.ps1 when $Script is given)
        param([string]$Root, [string]$Script)
        $m = @{}
        $rootFull = (Resolve-Path -LiteralPath $Root).Path.TrimEnd('\') + '\'
        foreach ($f in @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force)) { $m[$f.FullName.Substring($rootFull.Length)] = Get-FileSig $f.FullName }
        if ($Script) { $m['Install-WTS.ps1'] = Get-FileSig $Script }
        return $m
    }
    function Compare-Manifest {
        # GitHub ($Remote) is the master: what is different, new, or only present locally
        param($Remote, $Local)
        $r = @{ Updated = @(); Added = @(); Removed = @(); Same = 0 }
        foreach ($k in @($Remote.Keys | Sort-Object)) {
            if (-not $Local.ContainsKey($k)) { $r.Added += $k }
            elseif ($Local[$k] -ne $Remote[$k]) { $r.Updated += $k }
            else { $r.Same++ }
        }
        foreach ($k in @($Local.Keys | Sort-Object)) { if (-not $Remote.ContainsKey($k)) { $r.Removed += $k } }
        return $r
    }
    function Sync-Module {
        # Makes every installed copy identical to $Src (GitHub): compares all files, then removes the old copy
        # completely and installs from scratch, so nothing from older versions is left behind.
        # Returns $true when files were changed.
        param([string]$Src, [string[]]$Targets, [int]$From, [int]$To, [bool]$SkipIfSame)
        $scriptCopy = Find-ScriptCopy $Src
        $srcRoot = (Resolve-Path -LiteralPath $Src).Path.TrimEnd('\') + '\'
        $files = @(Get-ChildItem -LiteralPath $Src -Recurse -File)
        Write-Bar $From 'Updating' 'comparing files with GitHub'
        $remote = Get-Manifest $Src $scriptCopy
        $total = [Math]::Max(1, $files.Count * $Targets.Count)
        $k = 0
        $changed = $false
        foreach ($t in $Targets) {
            $exists = Test-Path -LiteralPath $t
            $local = @{}
            if ($exists) { $local = Get-Manifest $t $null }
            $d = Compare-Manifest $remote $local
            $nDiff = $d.Updated.Count + $d.Added.Count + $d.Removed.Count
            if ($exists) {
                Write-Log 'INFO' ('{0}: {1} changed, {2} new, {3} only local (will be deleted), {4} identical' -f $t, $d.Updated.Count, $d.Added.Count, $d.Removed.Count, $d.Same)
                if ($SkipIfSame -and $nDiff -eq 0 -and -not $opt.Force) {
                    Write-Log 'OK' "$t is identical to GitHub ($($d.Same) files): nothing to update."
                    $k += $files.Count
                    Write-Bar ($From + (($To - $From) * $k / $total)) 'Updating' 'already identical'
                    continue
                }
                Write-Log 'INFO' "Removing the old files in $t"
                try { Remove-Item -LiteralPath $t -Recurse -Force } catch { Write-Log 'WARN' "Could not remove all old files ($($_.Exception.Message)); close other terminal tabs and retry if problems remain." }
            }
            [void](New-Item -ItemType Directory -Force -Path $t)
            foreach ($f in $files) {
                $rel = $f.FullName.Substring($srcRoot.Length)
                $dst = Join-Path $t $rel
                [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst))
                Copy-Item -LiteralPath $f.FullName -Destination $dst -Force
                $k++
                Write-Bar ($From + (($To - $From) * $k / $total)) 'Installing' 'copying files'
            }
            if ($scriptCopy) { Copy-Item -LiteralPath $scriptCopy -Destination (Join-Path $t 'Install-WTS.ps1') -Force }
            try { Get-ChildItem -LiteralPath $t -Recurse -File | Unblock-File -ErrorAction SilentlyContinue } catch { }
            $after = Get-Manifest $t $null
            $bad = Compare-Manifest $remote $after
            $nBad = $bad.Updated.Count + $bad.Added.Count + $bad.Removed.Count
            if ($nBad -gt 0) { Write-Log 'WARN' "$nBad file(s) in $t differ from GitHub after copying (locked by another terminal tab?). Close other tabs and run WTS --update again." }
            else { Write-Log 'OK' "Installed to $t ($($remote.Count) files, verified against GitHub)" }
            [void]$st.Report.Add([pscustomobject]@{ Target = $t; Existed = $exists; Diff = $d })
            $changed = $true
        }
        return $changed
    }
    function Show-Report {
        # Final list: what was updated, added and deleted.
        $items = New-Object System.Collections.Generic.List[object]
        $multi = ($st.Report.Count -gt 1)
        foreach ($r in $st.Report) {
            if (-not $r.Existed) { continue }
            $pre = ''
            if ($multi) { $pre = $r.Target + '\' }
            foreach ($x in $r.Diff.Updated) { [void]$items.Add(@('UPD', ($pre + $x))) }
            foreach ($x in $r.Diff.Added)   { [void]$items.Add(@('NEW', ($pre + $x))) }
            foreach ($x in $r.Diff.Removed) { [void]$items.Add(@('DEL', ($pre + $x + '   (not in this version)'))) }
        }
        foreach ($x in $st.Legacy) { [void]$items.Add(@('DEL', $x)) }
        $fresh = 0
        foreach ($r in $st.Report) { if (-not $r.Existed) { $fresh++ } }
        if ($items.Count -eq 0) { return }
        Write-Host ''
        $shown = 0
        foreach ($it in $items) {
            if ($shown -ge 60) { try { Add-Content -LiteralPath $logFile -Value ('{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $it[0], $it[1]) -Encoding UTF8 } catch { } ; continue }
            Write-Log $it[0] $it[1]
            $shown++
        }
        if ($items.Count -gt 60) { Write-Log 'INFO' ("... and {0} more (all are in the log: {1})" -f ($items.Count - 60), $logFile) }
        $u = @($items | Where-Object { $_[0] -eq 'UPD' }).Count
        $a = @($items | Where-Object { $_[0] -eq 'NEW' }).Count
        $dl = @($items | Where-Object { $_[0] -eq 'DEL' }).Count
        Write-Log 'INFO' "Summary: $u updated, $a new, $dl deleted."
    }
    function Remove-Legacy {
        # Leftovers of older versions: the old project names as modules, and the old Install.ps1 script.
        foreach ($root in @((Join-Path $docs 'PowerShell\Modules'), (Join-Path $docs 'WindowsPowerShell\Modules'))) {
            foreach ($n in @('WTautoS', 'WTAutosuggest')) {
                $p = Join-Path $root $n
                if (Test-Path -LiteralPath $p) {
                    try { Remove-Item -LiteralPath $p -Recurse -Force; [void]$st.Legacy.Add("$p   (old module name)") }
                    catch { Write-Log 'WARN' "Could not remove the old module folder $p : $($_.Exception.Message)" }
                }
            }
        }
        foreach ($x in $appInstalls) {
            foreach ($rel in @('Install.ps1', 'WTS\Install.ps1')) {
                $f = Join-Path $x.Path $rel
                if (Test-Path -LiteralPath $f) {
                    try { Remove-Item -LiteralPath $f -Force; [void]$st.Legacy.Add("$f   (old installer script)") }
                    catch { Write-Log 'WARN' "Could not remove $f : $($_.Exception.Message)" }
                }
            }
        }
    }
    function Get-ProfileFiles {
        return @((Join-Path $docs 'PowerShell\profile.ps1'), (Join-Path $docs 'WindowsPowerShell\profile.ps1'))
    }
    function Remove-ProfileBlock {
        foreach ($pf in (Get-ProfileFiles)) {
            if (-not (Test-Path -LiteralPath $pf)) { continue }
            $text = [IO.File]::ReadAllText($pf)
            $new = [regex]::Replace($text, $blockRx, "`r`n")
            if ($new -ne $text) {
                if ([string]::IsNullOrWhiteSpace($new)) { Remove-Item -LiteralPath $pf -Force }
                else { [IO.File]::WriteAllText($pf, $new.TrimEnd() + "`r`n", $utf8) }
                Write-Log 'INFO' "Removed the WTS block from $pf"
            }
        }
    }
    function Get-BlockText {
        return "`r`n$markBegin`r`nif (`$env:WT_SESSION -and `$Host.Name -eq 'ConsoleHost') { Import-Module WTS -DisableNameChecking -ErrorAction SilentlyContinue; if (Get-Command WTS-Enable -ErrorAction SilentlyContinue) { WTS-Enable } }`r`n$markEnd`r`n"
    }
    function Update-ProfileBlocks {
        # Rewrites every existing WTS block (also those of older versions) with the current text, so an
        # old "Import-Module WTS" becomes "Import-Module WTS -DisableNameChecking" and old command names are replaced.
        # With -AddCurrent (--profile) the block is also added to the profile of this PowerShell edition.
        param([bool]$AddCurrent)
        $files = @()
        foreach ($pf in (Get-ProfileFiles)) {
            if ((Test-Path -LiteralPath $pf) -and ([regex]::IsMatch([IO.File]::ReadAllText($pf), $blockRx))) { $files += $pf }
        }
        if ($AddCurrent) {
            $cur = (Get-ProfileFiles)[0]
            if ($PSVersionTable.PSEdition -eq 'Desktop') { $cur = (Get-ProfileFiles)[1] }
            if ($files -notcontains $cur) { $files += $cur }
        }
        $changed = $false
        $block = Get-BlockText
        foreach ($pf in $files) {
            $text = ''
            if (Test-Path -LiteralPath $pf) { $text = [IO.File]::ReadAllText($pf) }
            $clean = ([regex]::Replace($text, $blockRx, "`r`n")).TrimEnd()
            if ($clean.Length -eq 0) { $new = $block.TrimStart() } else { $new = $clean + "`r`n" + $block }
            if ($new -ne $text) {
                [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent $pf))
                [IO.File]::WriteAllText($pf, $new, $utf8)
                Write-Log 'OK' "WTS startup block written to $pf (Import-Module WTS -DisableNameChecking)"
                $changed = $true
            }
        }
        return $changed
    }
    function Show-Leftovers {
        # Things the installer does not change by itself: tell the user.
        foreach ($pf in (Get-ProfileFiles)) {
            if (-not (Test-Path -LiteralPath $pf)) { continue }
            $text = [regex]::Replace([IO.File]::ReadAllText($pf), $blockRx, '')
            if ($text -match '(?m)^(?!\s*#)[^\r\n]*\bImport-Module\s+WTS\b(?![^\r\n]*DisableNameChecking)' -or $text -match '(?m)^(?!\s*#)[^\r\n]*\b(Enable|Disable|Tog|Switch)-WTS\b') {
                Write-Log 'WARN' "$pf has its own 'Import-Module WTS' / old command line outside the WTS block. Remove it (WTS-Enable is the new name) or add -DisableNameChecking."
            }
        }
        $mine = @(Get-ModuleTargets)
        foreach ($e in @([string]$env:PSModulePath -split ';')) {
            $e = $e.Trim().TrimEnd('\')
            if (-not $e) { continue }
            $c = Join-Path $e 'WTS'
            if ((Test-Path -LiteralPath (Join-Path $c 'WTS.psd1')) -and ($mine -notcontains $c)) {
                Write-Log 'WARN' "Another copy of WTS exists at $c (not managed by this installer). Delete it if it conflicts."
            }
        }
    }
    function Invoke-InstallFlow {
        # $Remote = download from GitHub, otherwise copy the local source. $SkipIfSame = do nothing when all files already match.
        param([bool]$Remote, [string]$LocalSrc, [string]$Verb, [bool]$SkipIfSame)
        $targets = @(Get-ModuleTargets)
        $src = $LocalSrc
        $curVer = $null
        if (Test-Path -LiteralPath (Join-Path $targets[0] 'WTS.psd1')) { $curVer = Read-ModuleVersion (Join-Path $targets[0] 'WTS.psd1') }
        $changed = $false
        if ($Remote) {
            $st.Tmp = Join-Path ([IO.Path]::GetTempPath()) ('wts-' + [Guid]::NewGuid().ToString('N'))
            [void](New-Item -ItemType Directory -Path $st.Tmp)
            $zip = Join-Path $st.Tmp 'src.zip'
            $ex = Join-Path $st.Tmp 'x'
            Write-Log 'INFO' "Downloading WTS ($($opt.Ref)) from github.com/$repo"
            Save-Download "https://github.com/$repo/archive/$($opt.Ref).zip" $zip 5 50
            Expand-Zip $zip $ex 50 62
            $psd1 = Get-ChildItem -LiteralPath $ex -Recurse -Filter 'WTS.psd1' | Select-Object -First 1
            if (-not $psd1) { throw 'WTS.psd1 was not found in the downloaded archive.' }
            $src = $psd1.DirectoryName
            $onlineVer = Read-ModuleVersion $psd1.FullName
            if ($curVer) {
                Write-Log 'INFO' "Installed version: $curVer   GitHub version ($($opt.Ref)): $onlineVer"
                if ($onlineVer -and (Compare-Ver $curVer $onlineVer) -gt 0) { Write-Log 'INFO' 'The installed copy is newer than GitHub; GitHub is the master, so it is synced to GitHub.' }
            } else { Write-Log 'INFO' "GitHub version ($($opt.Ref)): $onlineVer" }
            $changed = Sync-Module $src $targets 62 95 $SkipIfSame
        } else {
            Write-Log 'INFO' "Using the local source $src"
            $changed = Sync-Module $src $targets 5 95 $false
        }
        Remove-Legacy
        $profChanged = Update-ProfileBlocks $opt.Profile
        Show-Leftovers
        $newVer = Read-ModuleVersion (Join-Path $targets[0] 'WTS.psd1')
        Write-Bar 100 $Verb 'done'
        Show-Report
        if ($changed -or $st.Legacy.Count -gt 0 -or $profChanged) {
            Write-Log 'OK' "WTS $newVer is ready."
            Write-Log 'INFO' 'Open a NEW Windows Terminal tab, then run:  Import-Module WTS -DisableNameChecking; WTS-Enable'
            Write-Log 'INFO' 'Short command: WTS --help   (WTS --update, WTS --version, WTS --uninstall)'
        } else {
            Write-Log 'OK' "WTS $newVer is up to date: every file is identical to GitHub."
        }
    }

    # ---------------------------------------------------------------- actions
    try {
        Write-Host ''
        Write-Host "WTS installer $ver" -ForegroundColor White
        Write-Log 'INFO' ("Action: {0}  (log: {1})" -f $opt.Action, $logFile)

        $installs = @(Get-Installs)
        $modInstalls = @($installs | Where-Object { $_.Kind -eq 'module' })
        $appInstalls = @($installs | Where-Object { $_.Kind -eq 'installer' })

        if ($opt.Action -eq 'version') {
            Write-Host "Install-WTS $ver"
            if ($installs.Count -eq 0) { Write-Host 'WTS is not installed.'; $global:LASTEXITCODE = 0; return }
            foreach ($x in $installs) { Write-Host ("WTS {0}  ({1}: {2})" -f $x.Version, $x.Kind, $x.Path) }
            $global:LASTEXITCODE = 0; return
        }

        if ($opt.Action -eq 'uninstall') {
            $removedAny = $false
            $st.Label = 'Uninstalling'
            Write-Bar 5 'Uninstalling' 'looking for WTS'
            $insideModule = $false
            try { if ($PSScriptRoot) { foreach ($x in $modInstalls) { if ($PSScriptRoot -like ($x.Path + '*')) { $insideModule = $true } } } } catch { }
            if ((Get-Module WTS) -and -not $insideModule) {
                try { if (Get-Command WTS-Disable -ErrorAction SilentlyContinue) { WTS-Disable *> $null }; Remove-Module WTS -Force -ErrorAction SilentlyContinue; Write-Log 'INFO' 'Unloaded WTS from this session.' } catch { }
            }
            $k = 0
            foreach ($x in $modInstalls) {
                $k++
                Write-Bar (10 + (60 * $k / [Math]::Max(1, $modInstalls.Count))) 'Uninstalling' 'removing module files'
                try { Remove-Item -LiteralPath $x.Path -Recurse -Force; Write-Log 'OK' "Removed $($x.Path)"; $removedAny = $true }
                catch { Write-Log 'WARN' "Could not remove $($x.Path): $($_.Exception.Message) (close terminal tabs using WTS and retry)" }
            }
            Write-Bar 80 'Uninstalling' 'cleaning profile'
            Remove-ProfileBlock
            Remove-Legacy
            foreach ($x in $st.Legacy) { Write-Log 'OK' "Removed $x" }
            $fr = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows Terminal\Fragments\WTS'
            if ((Test-Path -LiteralPath $fr) -and ($appInstalls.Count -eq 0)) { Remove-Item -LiteralPath $fr -Recurse -Force -ErrorAction SilentlyContinue; Write-Log 'INFO' 'Removed the Windows Terminal profile fragment.' }
            $settingsDir = Join-Path $env:APPDATA 'WTS'
            if ($opt.Purge) {
                if (Test-Path -LiteralPath $settingsDir) { Remove-Item -LiteralPath $settingsDir -Recurse -Force -ErrorAction SilentlyContinue; Write-Log 'OK' "Deleted settings $settingsDir" }
            } elseif (Test-Path -LiteralPath $settingsDir) { Write-Log 'INFO' "Settings kept in $settingsDir (use --purge to delete them)." }
            foreach ($x in $appInstalls) { Write-Log 'WARN' "WTS was also installed with the Windows installer ($($x.Path)). Remove it in Windows Settings > Apps > WTS." }
            if ($removedAny) { Write-Log 'OK' 'WTS was uninstalled. Close open terminal tabs to unload it.' }
            elseif ($appInstalls.Count -eq 0) { Write-Log 'INFO' 'WTS was not installed (nothing to remove).' }
            Write-Bar 100 'Uninstalling' 'done'
            $global:LASTEXITCODE = 0; return
        }

        $local = Find-LocalSource
        $action = $opt.Action
        if ($action -eq 'auto') {
            if ($local -and -not $opt.RefSet) { $action = 'install' }
            elseif ($modInstalls.Count -gt 0) { $action = 'update' }
            else { $action = 'install' }
            Write-Log 'INFO' "No option given: $action"
        }

        if ($action -eq 'update') {
            $st.Label = 'Updating'
            if ($modInstalls.Count -eq 0) {
                if ($appInstalls.Count -gt 0 -and -not $opt.Force) {
                    Write-Log 'WARN' "WTS $($appInstalls[0].Version) was installed with the Windows installer. Run the newer WTS-Setup from the Releases page, or use --force to install the module copy anyway."
                    $global:LASTEXITCODE = 0; return
                }
                Write-Log 'INFO' 'WTS is not installed yet: installing it.'
            } else {
                Write-Log 'INFO' "Installed: WTS $($modInstalls[0].Version). Comparing every file with GitHub ($($opt.Ref)); GitHub is the master."
            }
            Invoke-InstallFlow $true $null 'Updating' $true
        } else {
            $st.Label = 'Installing'
            if ($local -and -not $opt.RefSet) { Invoke-InstallFlow $false $local 'Installing' $false }
            else { Invoke-InstallFlow $true $null 'Installing' $false }
        }
        $global:LASTEXITCODE = 0
    } catch {
        Close-Bar
        Write-Log 'ERROR' $_.Exception.Message
        Write-Log 'INFO' "Details: $logFile"
        $global:LASTEXITCODE = 1
    } finally {
        if ($st.Tmp -and (Test-Path -LiteralPath $st.Tmp)) { Remove-Item -LiteralPath $st.Tmp -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

$WTSInstallerArgs = @($args)
if ($WTSInstallerArgs.Count -eq 0 -and $env:WTS_ARGS) { $WTSInstallerArgs = @($env:WTS_ARGS -split '\s+' | Where-Object { $_ }) }
$WTSFromFile = $false
try { if ($PSCommandPath) { $WTSFromFile = $true } } catch { }
Invoke-WTSInstaller $WTSInstallerArgs $WTSFromFile
Remove-Item Function:\Invoke-WTSInstaller -ErrorAction SilentlyContinue
Remove-Variable WTSInstallerArgs, WTSFromFile -ErrorAction SilentlyContinue
