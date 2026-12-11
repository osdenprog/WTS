# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
#------------------------------------------------------------------------------
# WTS - Performance counters. Cheap (one Stopwatch tick per stage) and always on, so that
# WTS-Perf can show where the time of a keystroke goes and which provider is slow.
#------------------------------------------------------------------------------

$script:WTSPerf = @{
    Stages  = @{}                 # name -> @{ N; Sum; Max; Last }
    Over    = @{}                 # provider -> consecutive calls over the time budget
    Demoted = @{}                 # provider -> reason (set when a slow provider was switched to on-request)
    Counter = @{ Pressed = 0; Skipped = 0; Narrowed = 0; Completed = 0; CacheHit = 0 }
}

function Get-WTSTick { [System.Diagnostics.Stopwatch]::GetTimestamp() }

function Get-WTSElapsedMs {
    param([long]$Since)
    ([System.Diagnostics.Stopwatch]::GetTimestamp() - $Since) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency
}

function Add-WTSPerf {
    param([string]$Stage, [double]$Ms)
    $s = $script:WTSPerf.Stages[$Stage]
    if (-not $s) { $s = @{ N = 0; Sum = 0.0; Max = 0.0; Last = 0.0 }; $script:WTSPerf.Stages[$Stage] = $s }
    $s.N++; $s.Sum += $Ms; $s.Last = $Ms
    if ($Ms -gt $s.Max) { $s.Max = $Ms }
}

function Step-WTSCounter {
    param([string]$Name)
    $script:WTSPerf.Counter[$Name] = 1 + [int]$script:WTSPerf.Counter[$Name]
}

function Test-WTSSlowProvider {
    # A provider that is over its time budget several times in a row is switched to on-request mode
    # (it is still available through its chord or Ctrl+Space) so that typing stays smooth.
    param($Provider, [double]$Ms)
    $budget = 0
    try { $budget = [int]$script:WTS.Settings.performance.slowProviderMs } catch { }
    if ($budget -le 0) { return }
    if (@('PowerShellCommandProvider', 'WTSProvider') -contains $Provider.Name) { return }
    if ($Provider.Mode -ne 'auto') { return }
    $n = $Provider.Name
    if ($Ms -gt $budget) { $script:WTSPerf.Over[$n] = 1 + [int]$script:WTSPerf.Over[$n] } else { $script:WTSPerf.Over[$n] = 0 }
    if ([int]$script:WTSPerf.Over[$n] -ge 4) {
        $Provider.Mode = 'manual'
        $script:WTSPerf.Demoted[$n] = ('took more than {0} ms {1} times in a row; now on request only' -f $budget, $script:WTSPerf.Over[$n])
        $script:WTSPerf.Over[$n] = 0
        Write-WTSLog "provider $n demoted to manual ($Ms ms)"
    }
}

function WTS-Perf {
    <#
    .SYNOPSIS
    Shows where the time of a suggestion goes (per stage and per provider) and what the speed-ups did.
    .DESCRIPTION
    Stage "key" is the whole time a key handler kept the shell busy after the key was inserted.
    Use -Reset to start counting again.
    #>
    [CmdletBinding()] param([switch]$Reset)
    if ($Reset) {
        $script:WTSPerf.Stages = @{}; $script:WTSPerf.Over = @{}; $script:WTSPerf.Demoted = @{}
        foreach ($k in @($script:WTSPerf.Counter.Keys)) { $script:WTSPerf.Counter[$k] = 0 }
        Write-Host 'WTS: performance counters reset.' -ForegroundColor Cyan
        return
    }
    $rows = foreach ($k in ($script:WTSPerf.Stages.Keys | Sort-Object)) {
        $s = $script:WTSPerf.Stages[$k]
        [pscustomobject]@{
            Stage = $k; Calls = $s.N
            AvgMs = [Math]::Round($s.Sum / [Math]::Max(1, $s.N), 2)
            MaxMs = [Math]::Round($s.Max, 1); LastMs = [Math]::Round($s.Last, 2)
        }
    }
    $rows
    $c = $script:WTSPerf.Counter
    Write-Host ("Keys handled: {0}   popups updated: {1}   skipped (more keys waiting): {2}   narrowed from cache: {3}" -f $c.Pressed, $c.Completed, $c.Skipped, $c.Narrowed) -ForegroundColor DarkGray
    $ws = if (Test-WTSWorkerReady) { 'running' } elseif ($script:WTS.Worker) { 'starting' } else { 'off (compat mode)' }
    Write-Host ("Background worker: {0}" -f $ws) -ForegroundColor DarkGray
    foreach ($d in $script:WTSPerf.Demoted.Keys) { Write-Host ("  {0}: {1}" -f $d, $script:WTSPerf.Demoted[$d]) -ForegroundColor Yellow }
}
