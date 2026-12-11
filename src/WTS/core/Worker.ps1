# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Background worker. One long-lived runspace on its own low-priority thread that runs the slow jobs of
# core\WorkerJobs.ps1 (tool catalog, command names, history, git refs, parameter help) so that the PSReadLine
# key handler never waits for them. The shell thread only reads finished results from $script:WTS.Shared
# (a synchronized hashtable) and asks for new ones with Send-WTSJob (a queue, returns at once).
# If a result is not ready yet the provider simply gives nothing for that key press; the next key press has it.
# Switch off with  "performance": { "backgroundWorker": false }  (then the same jobs run synchronously).
#------------------------------------------------------------------------------

$script:WTSJobSent = @{}      # job id -> UTC time it was queued (avoids queueing the same job again and again)

function Initialize-WTSShared {
    if ($script:WTS.Shared) { return }
    $script:WTS.Shared = [hashtable]::Synchronized(@{
        Ready     = $false
        LastError = $null
        Catalog   = $null
        Names     = $null
        NameText  = $null
        History   = $null
        Git       = [hashtable]::Synchronized(@{})
        ParamTips = [hashtable]::Synchronized(@{})
        Syntax    = [hashtable]::Synchronized(@{})
    })
}

function Test-WTSWorkerReady {
    $w = $script:WTS.Worker
    [bool]($w -and $script:WTS.Shared -and $script:WTS.Shared.Ready)
}

function Start-WTSWorker {
    Initialize-WTSShared
    if ($script:WTS.Worker) { return $true }
    $perf = $script:WTS.Settings.performance
    if ($perf -and -not [bool]$perf.backgroundWorker) { return $false }
    try {
        $root = $script:WTSModuleRoot
        $boot = [System.IO.File]::ReadAllText((Join-Path $root 'core\Catalog.ps1')) + "`r`n" +
                [System.IO.File]::ReadAllText((Join-Path $root 'core\WorkerJobs.ps1')) + "`r`n" + @'
try { [System.Threading.Thread]::CurrentThread.Priority = [System.Threading.ThreadPriority]::BelowNormal } catch { }
$WTSShared.Ready = $true
foreach ($job in $WTSQ.GetConsumingEnumerable()) {
    try { Invoke-WTSWorkerJob $job $WTSShared } catch { $WTSShared.LastError = [string]$_ }
}
'@
        $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
        $rs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace($iss)
        $rs.ApartmentState = [System.Threading.ApartmentState]::MTA
        $rs.ThreadOptions = [System.Management.Automation.Runspaces.PSThreadOptions]::UseNewThread
        $rs.Open()
        $q = New-Object 'System.Collections.Concurrent.BlockingCollection[object]'
        $rs.SessionStateProxy.SetVariable('WTSQ', $q)
        $rs.SessionStateProxy.SetVariable('WTSShared', $script:WTS.Shared)
        $ps = [System.Management.Automation.PowerShell]::Create()
        $ps.Runspace = $rs
        [void]$ps.AddScript($boot)
        $handle = $ps.BeginInvoke()
        $script:WTS.Worker = [pscustomobject]@{ Runspace = $rs; PS = $ps; Queue = $q; Handle = $handle }
        return $true
    } catch {
        Write-WTSLog "worker start failed: $_"
        $script:WTS.Worker = $null
        return $false
    }
}

function Stop-WTSWorker {
    $w = $script:WTS.Worker
    $script:WTS.Worker = $null
    if (-not $w) { return }
    try { $w.Queue.CompleteAdding() } catch { }
    try { [void]$w.PS.BeginStop($null, $null) } catch { }
    try { [void]$w.Runspace.CloseAsync() } catch { }
    $script:WTSJobSent = @{}
    if ($script:WTS.Shared) { $script:WTS.Shared.Ready = $false }
}

function Send-WTSJob {
    # Queue a job for the worker (returns at once). Without a worker the job runs here, synchronously.
    # The same job id is not queued again for $RepeatAfterSec seconds.
    param([Parameter(Mandatory)][string]$Type, [string]$Key = '', [hashtable]$Data = @{}, [int]$RepeatAfterSec = 20)
    Initialize-WTSShared
    $id = $Type + '|' + $Key
    $now = [DateTime]::UtcNow
    $t = $script:WTSJobSent[$id]
    if ($t -and ($now - $t).TotalSeconds -lt $RepeatAfterSec) { return $false }
    $script:WTSJobSent[$id] = $now
    $job = @{ Type = $Type; Key = $Key }
    foreach ($k in $Data.Keys) { $job[$k] = $Data[$k] }
    $w = $script:WTS.Worker
    if ($w) {
        try { return [bool]$w.Queue.TryAdd($job) } catch { return $false }
    }
    try { Invoke-WTSWorkerJob $job $script:WTS.Shared } catch { Write-WTSLog "job $Type : $_" }
    return $true
}

function Start-WTSBackground {
    # Called by WTS-Enable: starts the worker and queues the jobs the popup needs first.
    [void](Start-WTSWorker)
    $snap = $null
    try { $snap = Update-WTSSnapshot } catch { Write-WTSLog "snapshot: $_" }
    [void](Send-WTSJob 'catalog' '' @{ Dir = (Join-Path $script:WTSModuleRoot 'providers\tools') } 3600)
    $extra = @()
    if ($snap) { $extra = $snap.Names }
    [void](Send-WTSJob 'names' '' @{ Extra = $extra } 3600)
    Request-WTSHistory
}

function Request-WTSHistory {
    # The PSReadLine history file is re-read by the worker only when it changed.
    try {
        if (-not $script:WTS.HistoryPath) { $script:WTS.HistoryPath = [string](Get-PSReadLineOption).HistorySavePath }
        if ($script:WTS.HistoryPath) { [void](Send-WTSJob 'history' ([string][long]([DateTime]::UtcNow.Ticks / 100000000)) @{ Path = $script:WTS.HistoryPath } 10) }
    } catch { }
}

function WTS-Refresh {
    <#
    .SYNOPSIS
    Re-reads what WTS keeps in memory: aliases, command names, history and git refs of the current folder.
    .DESCRIPTION
    WTS does this by itself in the background (command names once per tab, history and git refs when they change).
    Run it after you install a module or define new functions/aliases in the tab and want them in the fuzzy search.
    #>
    [CmdletBinding()] param()
    if (-not $script:WTS.Enabled) { Write-Warning 'WTS is not enabled in this tab.'; return }
    $script:WTSJobSent = @{}
    $script:WTSFuzzyCache = @{ Word = ''; Stamp = [DateTime]::MinValue; Items = @() }
    $script:WTS.Shared.ParamTips.Clear()
    $script:WTS.Shared.Syntax.Clear()
    $snap = Update-WTSSnapshot
    [void](Send-WTSJob 'names' ([string][DateTime]::UtcNow.Ticks) @{ Extra = $snap.Names } 1)
    Request-WTSHistory
    $cwd = Get-WTSCwd
    $script:WTS.Cwd = $cwd
    [void](Get-WTSGitInfo $cwd -Force)
    Write-Host 'WTS: refreshing aliases, command names, history and git refs in the background.' -ForegroundColor Cyan
}
