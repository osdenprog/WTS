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
# (The Windows .exe installers are built from installer\Inno, installer\Dotnet and installer\NSIS.)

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

    $opt = @{ Action = 'auto'; Profile = $false; Ref = 'main'; Force = $false; Quiet = $false; NoProgress = $false; Purge = $false; RefSet = $false }
    $st  = @{ BarOpen = $false; LastPct = -100; Interactive = $false; Tmp = $null; Label = ''; LastLine = '' }
    try { $st.Interactive = (-not [Console]::IsOutputRedirected) -and ($Host.Name -eq 'ConsoleHost') } catch { }

    # ---------------------------------------------------------------- output helpers
    function Close-Bar {
        if ($st.BarOpen) { [Console]::WriteLine(); $st.BarOpen = $false }
    }
    function Write-Log {
        param([string]$Level, [string]$Msg)
        try { Add-Content -LiteralPath $logFile -Value ('{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Msg) -Encoding UTF8 } catch { }
        if ($opt.Quiet -and $Level -ne 'ERROR') { return }
        # One bar at the bottom: wipe it, print the log line above it, draw the bar again.
        $redraw = $false
        if ($st.BarOpen) {
            $redraw = $true
            [Console]::Write("`r" + (' ' * $st.LastLine.Length) + "`r")
        }
        $color = 'Gray'
        if ($Level -eq 'INFO') { $color = 'Cyan' } elseif ($Level -eq 'OK') { $color = 'Green' } elseif ($Level -eq 'WARN') { $color = 'Yellow' } elseif ($Level -eq 'ERROR') { $color = 'Red' }
        Write-Host ('  [{0}] {1}' -f $Level.PadRight(5), $Msg) -ForegroundColor $color
        if ($redraw) { [Console]::Write($st.LastLine) }
    }
    function Write-Bar {
        # Progress bar like Julia's package manager:  Installing  [=========>          ]  45%  note
        param([int]$Pct, [string]$Label, [string]$Note = '')
        if ($opt.Quiet -or $opt.NoProgress) { return }
        if ($st.Label) { $Label = $st.Label }          # one overall bar: the label stays, the note shows the step
        $p = [Math]::Max(0, [Math]::Min(100, $Pct))
        $w = 28
        $n = [int][Math]::Floor($w * $p / 100)
        if ($n -ge $w) { $bar = '=' * $w } else { $bar = ('=' * $n) + '>' + (' ' * ($w - $n - 1)) }
        $line = '  {0,-11} [{1}] {2,3}%  {3}' -f $Label, $bar, $p, $Note
        if ($st.Interactive) {
            $max = 78
            try { $max = [Math]::Max(40, [Math]::Min(100, $Host.UI.RawUI.WindowSize.Width - 1)) } catch { }
            if ($line.Length -gt $max) { $line = $line.Substring(0, $max) }
            $st.LastLine = "`r" + $line.PadRight($max)
            [Console]::Write($st.LastLine)
            $st.BarOpen = $true
            if ($p -ge 100) { Close-Bar }
        } elseif ($p -ge $st.LastPct + 25 -or $p -ge 100) {
            $st.LastPct = $p
            Write-Host $line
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
  --update            Update WTS to the newest version. Checks the installed and the online
                      version first and does nothing when you are already up to date.
  --install           Install (or reinstall): old files are removed first, then WTS is installed.
                      Uses the files next to this script when present, otherwise downloads from GitHub.
  --uninstall         Remove WTS: module files and the profile block. Your settings are kept.
  --purge             Together with --uninstall: also delete the settings in %APPDATA%\WTS.
  --profile           Enable WTS in every PowerShell tab (adds a marked block to your profile).
  --ref <name>        Use this GitHub branch, tag or commit (default: main), e.g. --ref v1.0.1
                      (with --install it downloads that version instead of using local files)
  --force             Install or update even when the version is already current.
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
    function Get-RemoteVersion {
        param([string]$Ref)
        $url = "https://raw.githubusercontent.com/$repo/$Ref/src/WTS/WTS.psd1"
        $text = [string](Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 25).Content
        $m = [regex]::Match($text, "ModuleVersion\s*=\s*'([^']+)'")
        if (-not $m.Success) { throw "could not read the online version from $url" }
        return $m.Groups[1].Value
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
                Write-Bar ($From + [int](($To - $From) * $frac)) 'Updating' ('downloading {0:N1} MB' -f ($read / 1048576.0))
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
                Write-Bar ($From + [int](($To - $From) * $k / $count)) 'Updating' "extracting $k/$count files"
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
    function Copy-Module {
        param([string]$Src, [string[]]$Targets, [int]$From, [int]$To)
        $files = @(Get-ChildItem -LiteralPath $Src -Recurse -File)
        $scriptCopy = Find-ScriptCopy $Src
        $total = [Math]::Max(1, $files.Count * $Targets.Count)
        $k = 0
        $srcRoot = (Resolve-Path -LiteralPath $Src).Path.TrimEnd('\') + '\'
        foreach ($t in $Targets) {
            if (Test-Path -LiteralPath $t) {
                Write-Log 'INFO' "Removing old files in $t"
                try { Remove-Item -LiteralPath $t -Recurse -Force } catch { Write-Log 'WARN' "Could not remove all old files ($($_.Exception.Message)); close other terminal tabs and retry if problems remain." }
            }
            [void](New-Item -ItemType Directory -Force -Path $t)
            foreach ($f in $files) {
                $rel = $f.FullName.Substring($srcRoot.Length)
                $dst = Join-Path $t $rel
                [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst))
                Copy-Item -LiteralPath $f.FullName -Destination $dst -Force
                $k++
                Write-Bar ($From + [int](($To - $From) * $k / $total)) 'Installing' 'copying files'
            }
            if ($scriptCopy) { Copy-Item -LiteralPath $scriptCopy -Destination (Join-Path $t 'Install-WTS.ps1') -Force }
            try { Get-ChildItem -LiteralPath $t -Recurse -File | Unblock-File -ErrorAction SilentlyContinue } catch { }
            Write-Log 'OK' "Installed to $t"
        }
    }
    function Get-ProfileFiles {
        return @((Join-Path $docs 'PowerShell\profile.ps1'), (Join-Path $docs 'WindowsPowerShell\profile.ps1'))
    }
    function Remove-ProfileBlock {
        foreach ($pf in (Get-ProfileFiles)) {
            if (-not (Test-Path -LiteralPath $pf)) { continue }
            $text = [IO.File]::ReadAllText($pf)
            $pattern = '(?s)\r?\n?' + [regex]::Escape($markBegin) + '.*?' + [regex]::Escape($markEnd) + '\r?\n?'
            $new = [regex]::Replace($text, $pattern, "`r`n")
            if ($new -ne $text) {
                if ([string]::IsNullOrWhiteSpace($new)) { Remove-Item -LiteralPath $pf -Force }
                else { [IO.File]::WriteAllText($pf, $new.TrimEnd() + "`r`n", $utf8) }
                Write-Log 'INFO' "Removed the WTS block from $pf"
            }
        }
    }
    function Add-ProfileBlock {
        $pf = if ($PSVersionTable.PSEdition -eq 'Desktop') { (Get-ProfileFiles)[1] } else { (Get-ProfileFiles)[0] }
        Remove-ProfileBlock
        [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent $pf))
        $block = "`r`n$markBegin`r`nif (`$env:WT_SESSION -and `$Host.Name -eq 'ConsoleHost') { Import-Module WTS -ErrorAction SilentlyContinue; if (Get-Command Enable-WTS -ErrorAction SilentlyContinue) { Enable-WTS } }`r`n$markEnd`r`n"
        $existing = if (Test-Path -LiteralPath $pf) { [IO.File]::ReadAllText($pf) } else { '' }
        [IO.File]::WriteAllText($pf, $existing + $block, $utf8)
        Write-Log 'OK' "WTS will start in every Windows Terminal tab (profile: $pf)"
    }
    function Invoke-InstallFlow {
        # $Remote = download from GitHub, otherwise copy the local source.
        param([bool]$Remote, [string]$LocalSrc, [string]$Verb)
        $targets = @(Get-ModuleTargets)
        $src = $LocalSrc
        if ($Remote) {
            $st.Tmp = Join-Path ([IO.Path]::GetTempPath()) ('wts-' + [Guid]::NewGuid().ToString('N'))
            [void](New-Item -ItemType Directory -Path $st.Tmp)
            $zip = Join-Path $st.Tmp 'src.zip'
            $ex = Join-Path $st.Tmp 'x'
            Write-Log 'INFO' "Downloading WTS ($($opt.Ref)) from github.com/$repo"
            Save-Download "https://github.com/$repo/archive/$($opt.Ref).zip" $zip 5 55
            Expand-Zip $zip $ex 55 70
            $psd1 = Get-ChildItem -LiteralPath $ex -Recurse -Filter 'WTS.psd1' | Select-Object -First 1
            if (-not $psd1) { throw 'WTS.psd1 was not found in the downloaded archive.' }
            $src = $psd1.DirectoryName
            Copy-Module $src $targets 70 97
        } else {
            Write-Log 'INFO' "Using the local source $src"
            Copy-Module $src $targets 5 97
        }
        if ($opt.Profile) { Add-ProfileBlock }
        $newVer = Read-ModuleVersion (Join-Path $targets[0] 'WTS.psd1')
        Write-Log 'OK' "WTS $newVer is ready."
        Write-Bar 100 $Verb 'done'
        Write-Log 'INFO' 'Open a NEW Windows Terminal tab, then run:  Import-Module WTS; Enable-WTS'
        Write-Log 'INFO' 'Short command: WTS --help   (WTS --update, WTS --version, WTS --uninstall)'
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
                try { if (Get-Command Disable-WTS -ErrorAction SilentlyContinue) { Disable-WTS *> $null }; Remove-Module WTS -Force -ErrorAction SilentlyContinue; Write-Log 'INFO' 'Unloaded WTS from this session.' } catch { }
            }
            $k = 0
            foreach ($x in $modInstalls) {
                $k++
                Write-Bar (10 + [int](60 * $k / [Math]::Max(1, $modInstalls.Count))) 'Uninstalling' 'removing module files'
                try { Remove-Item -LiteralPath $x.Path -Recurse -Force; Write-Log 'OK' "Removed $($x.Path)"; $removedAny = $true }
                catch { Write-Log 'WARN' "Could not remove $($x.Path): $($_.Exception.Message) (close terminal tabs using WTS and retry)" }
            }
            Write-Bar 80 'Uninstalling' 'cleaning profile'
            Remove-ProfileBlock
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
                $cur = $modInstalls[0].Version
                Write-Bar 2 'Updating' 'checking the online version'
                $remoteVer = Get-RemoteVersion $opt.Ref
                Write-Log 'INFO' "Installed version: $cur   online version ($($opt.Ref)): $remoteVer"
                if ((Compare-Ver $remoteVer $cur) -le 0 -and -not $opt.Force) {
                    Write-Log 'OK' "WTS $cur is already up to date. (Use --force to reinstall.)"
                    Write-Bar 100 'Updating' 'up to date'
                    $global:LASTEXITCODE = 0; return
                }
            }
            Invoke-InstallFlow $true $null 'Updating'
        } else {
            $st.Label = 'Installing'
            if ($local -and -not $opt.RefSet) { Invoke-InstallFlow $false $local 'Installing' }
            else { Invoke-InstallFlow $true $null 'Installing' }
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
