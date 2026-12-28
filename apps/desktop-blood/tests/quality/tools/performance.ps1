# Startup, memory, idle CPU and interaction benchmark harness (task 11.01).
# Reads fixtures/quality/benchmark_matrix.txt and runs the integrated executable.
# Records raw samples + p50/p95; updates never touch source or user data.
param(
    [string]$Exe = '',
    [string]$Fixture = '',
    [string]$OutputDir = '',
    [string]$Kind = '',
    [string]$CaseId = '',
    [int]$RepetitionsOverride = 0,
    [int]$WarmupOverride = -1,
    [int]$WindowTimeoutMs = 15000,
    [int]$ReadyTimeoutMs = 15000,
    [int]$SettleMs = 1500,
    [int]$IdleCpuMs = 3000,
    [int]$InteractionRepetitions = 8,
    [double]$MaxIdleCpuPercent = 2.0,
    [double]$MaxInputP95Ms = 100.0,
    [int]$RenderTimeoutMs = 60000,
    [string[]]$ExtraArgs = @(),
    [switch]$AllowMissing
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'quality_common.ps1')

if ([string]::IsNullOrWhiteSpace($Exe)) { $Exe = Join-Path (Get-QualityRepoRoot) 'target\blood-check\anvil-blood.exe' }
if ([string]::IsNullOrWhiteSpace($Fixture)) { $Fixture = Join-Path (Get-QualityFixtureRoot) 'benchmark_matrix.txt' }
if ([string]::IsNullOrWhiteSpace($OutputDir)) { $OutputDir = Join-Path (Get-QualityDefaultOutputRoot) 'performance' }
$OutputDir = Ensure-QualityDirectory $OutputDir

if (-not (Test-Path -LiteralPath $Exe)) {
    if ($AllowMissing) { Write-Output "BLOCKED: executable not found at $Exe"; exit 2 }
    throw "Executable not found: $Exe"
}
$Exe = (Resolve-Path -LiteralPath $Exe).Path
$repoRoot = Get-QualityRepoRoot
$fixtureData = Read-QualityPipeFixture -Path $Fixture -ExpectedFields 8
$fixtureRevision = $fixtureData.metadata['fixture_revision']
$matrixWarmup = [int]$fixtureData.metadata['warmup']
$minRepetitions = [int]$fixtureData.metadata['min_repetitions']
if ($WarmupOverride -ge 0) { $matrixWarmup = $WarmupOverride }

$cases = @()
foreach ($row in $fixtureData.rows) {
    $f = $row.fields
    $case = [pscustomobject]@{
        id = $f[0]
        kind = $f[1]
        scene = $f[2]
        theme = $f[3]
        scale = [int]$f[4]
        width = [int]$f[5]
        height = [int]$f[6]
        repetitions = [int]$f[7]
    }
    if ($RepetitionsOverride -gt 0) { $case.repetitions = $RepetitionsOverride }
    if (-not [string]::IsNullOrWhiteSpace($Kind) -and $case.kind -ne $Kind) { continue }
    if (-not [string]::IsNullOrWhiteSpace($CaseId) -and $case.id -ne $CaseId) { continue }
    $cases += $case
}
if ($cases.Count -eq 0) { throw "No benchmark cases matched filters Kind='$Kind' CaseId='$CaseId'" }

$sceneTargets = @{
    'long-chat' = @('Message composer', 'turn 1000', 'Copy answer')
    'accessibility' = @('Message composer', 'Approval required', 'Anvil Accessibility Guide')
    'rendering' = @('Message composer', 'Conversation', 'Anvil')
    'empty' = @('Message composer', 'Anvil', 'New chat')
}
$sceneScrollTargets = @{
    'long-chat' = 'turn 1000'
    'accessibility' = 'Update notes.md'
    'rendering' = 'Conversation'
    'empty' = 'Anvil'
}

function New-LiveArguments {
    param($Case)
    return @('--scene', $Case.scene, '--theme', $Case.theme, '--size', ("{0}x{1}" -f $Case.width, $Case.height), '--scale', [string]$Case.scale) + $ExtraArgs
}

function Start-QualityLive {
    param($Case, [int]$WindowTimeoutMs = 15000, [int]$ReadyTimeoutMs = 15000)
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $arguments = New-LiveArguments $Case
    $process = Start-Process -FilePath $Exe -ArgumentList (Format-QualityArguments $arguments) -WorkingDirectory $repoRoot -PassThru
    $handle = [IntPtr]::Zero
    $firstHandleMs = $null
    while ($watch.ElapsedMilliseconds -lt $WindowTimeoutMs) {
        $process.Refresh()
        if ($process.HasExited) { break }
        $handle = [BloodQualityWin32]::FindVisibleWindow($process.Id)
        if ($handle -ne [IntPtr]::Zero) {
            $firstHandleMs = $watch.Elapsed.TotalMilliseconds
            break
        }
        Start-Sleep -Milliseconds 10
    }
    if ($handle -eq [IntPtr]::Zero) {
        return @{ process = $process; handle = $handle; root = $null; watch = $watch; firstHandleMs = $firstHandleMs; firstTreeMs = $null; error = 'window handle not found'; arguments = $arguments }
    }
    [void][BloodQualityWin32]::ShowWindowAsync($handle, 5)
    [void][BloodQualityWin32]::SetForegroundWindow($handle)
    $root = Get-QualityRootElement -Handle $handle -TimeoutMs $ReadyTimeoutMs
    if ($null -eq $root) {
        return @{ process = $process; handle = $handle; root = $null; watch = $watch; firstHandleMs = $firstHandleMs; firstTreeMs = $null; error = 'automation root unavailable'; arguments = $arguments }
    }
    $firstTreeMs = $null
    while ($watch.ElapsedMilliseconds -lt $ReadyTimeoutMs) {
        $process.Refresh()
        if ($process.HasExited) { break }
        $elements = Get-QualityElements $root
        if ($elements.Count -gt 0) { $firstTreeMs = $watch.Elapsed.TotalMilliseconds; break }
        Start-Sleep -Milliseconds 20
    }
    $errorText = ''
    if ($null -eq $firstTreeMs) { $errorText = 'no automation elements became visible' }
    return @{ process = $process; handle = $handle; root = $root; watch = $watch; firstHandleMs = $firstHandleMs; firstTreeMs = $firstTreeMs; error = $errorText; arguments = $arguments }
}

function Wait-QualityInteractive {
    param($Session, $Case, [int]$ReadyTimeoutMs = 15000)
    if ($null -eq $Session.root) { return @{ found = $false; element = $null; name = ''; firstInteractiveMs = $null } }
    $fragments = $sceneTargets[$Case.scene]
    if ($null -eq $fragments) { $fragments = @('Message composer') }
    while ($Session.watch.ElapsedMilliseconds -lt $ReadyTimeoutMs) {
        $Session.process.Refresh()
        if ($Session.process.HasExited) { break }
        foreach ($fragment in $fragments) {
            $element = Get-QualityElementByFragment -Root $Session.root -Fragment $fragment
            if ($null -ne $element) {
                $name = Get-QualityElementName $element
                if (-not [string]::IsNullOrWhiteSpace($name)) {
                    return @{ found = $true; element = $element; name = $name; firstInteractiveMs = $Session.watch.Elapsed.TotalMilliseconds; fragment = $fragment }
                }
            }
        }
        try {
            $elements = Get-QualityElements $Session.root
            foreach ($element in $elements) {
                $name = Get-QualityElementName $element
                if (-not [string]::IsNullOrWhiteSpace($name)) {
                    return @{ found = $true; element = $element; name = $name; firstInteractiveMs = $Session.watch.Elapsed.TotalMilliseconds; fragment = '<any-named>' }
                }
            }
        } catch { }
        Start-Sleep -Milliseconds 25
    }
    return @{ found = $false; element = $null; name = ''; firstInteractiveMs = $null; fragment = '' }
}

function Stop-QualityLive {
    param($Session)
    if ($null -eq $Session -or $null -eq $Session.process) { return @{ cleanClose = $false; exitCode = $null } }
    $clean = Close-QualityProcess -Process $Session.process -GracefulMs 5000
    $exitCode = $null
    try { $exitCode = $Session.process.ExitCode } catch { $exitCode = $null }
    try { $Session.process.Dispose() } catch { }
    return @{ cleanClose = $clean; exitCode = $exitCode }
}

function Add-Metric {
    param($Record, [string]$Name, [string]$Unit, $Samples)
    $doubles = @($Samples | ForEach-Object { [double]$_ })
    $Record.metrics[$Name] = [ordered]@{
        unit = $Unit
        samples = $doubles
        stats = Get-QualityStats -Samples $doubles
    }
}

function Invoke-LiveMeasurements {
    param($Case, [bool]$MeasureMemory, [bool]$MeasureCpu)
    $samples = [ordered]@{
        firstHandleMs = @()
        firstTreeMs = @()
        firstInteractiveMs = @()
        workingSetBytes = @()
        peakWorkingSetBytes = @()
        privateBytes = @()
        idleCpuPercent = @()
        cpuMsPerSec = @()
    }
    $failures = New-Object System.Collections.Generic.List[string]
    $totalRuns = $matrixWarmup + $Case.repetitions
    $blocked = $false
    $failed = $false
    for ($run = 0; $run -lt $totalRuns; $run++) {
        $isWarmup = ($run -lt $matrixWarmup)
        $session = Start-QualityLive -Case $Case -WindowTimeoutMs $WindowTimeoutMs -ReadyTimeoutMs $ReadyTimeoutMs
        $ready = Wait-QualityInteractive -Session $session -Case $Case -ReadyTimeoutMs $ReadyTimeoutMs
        if (-not $isWarmup) {
            if ($null -ne $session.firstHandleMs) { $samples.firstHandleMs += [double]$session.firstHandleMs }
            if ($null -ne $session.firstTreeMs) { $samples.firstTreeMs += [double]$session.firstTreeMs }
            if ($null -ne $ready.firstInteractiveMs) { $samples.firstInteractiveMs += [double]$ready.firstInteractiveMs }
        }
        $runError = $session.error
        if ([string]::IsNullOrEmpty($runError) -and -not $ready.found) { $runError = 'no interactive element became available' }
        if ($MeasureMemory -and [string]::IsNullOrEmpty($runError)) {
            Start-Sleep -Milliseconds $SettleMs
            try {
                $session.process.Refresh()
                if (-not $isWarmup) {
                    $samples.workingSetBytes += [double]$session.process.WorkingSet64
                    $samples.peakWorkingSetBytes += [double]$session.process.PeakWorkingSet64
                    $samples.privateBytes += [double]$session.process.PrivateMemorySize64
                }
            } catch {
                $runError = "memory read failed: $($_.Exception.Message)"
            }
        }
        if ($MeasureCpu -and [string]::IsNullOrEmpty($runError)) {
            Start-Sleep -Milliseconds $SettleMs
            try {
                $session.process.Refresh()
                $cpuStart = $session.process.TotalProcessorTime.TotalMilliseconds
                $cpuWatch = [System.Diagnostics.Stopwatch]::StartNew()
                Start-Sleep -Milliseconds $IdleCpuMs
                $cpuWatch.Stop()
                $session.process.Refresh()
                $cpuEnd = $session.process.TotalProcessorTime.TotalMilliseconds
                $delta = [Math]::Max(0.0, $cpuEnd - $cpuStart)
                $elapsed = [Math]::Max(1.0, $cpuWatch.Elapsed.TotalMilliseconds)
                if (-not $isWarmup) {
                    $samples.idleCpuPercent += ($delta / $elapsed * 100.0)
                    $samples.cpuMsPerSec += ($delta / ($elapsed / 1000.0))
                }
            } catch {
                $runError = "cpu read failed: $($_.Exception.Message)"
            }
        }
        $closed = Stop-QualityLive -Session $session
        if (-not $isWarmup) {
            if (-not $closed.cleanClose) { $failed = $true; $failures.Add("run $run did not close gracefully") }
            if ($null -ne $closed.exitCode -and $closed.exitCode -ne 0) { $failed = $true; $failures.Add("run $run exited with code $($closed.exitCode)") }
        }
        if (-not [string]::IsNullOrEmpty($runError)) {
            if (-not $isWarmup) {
                $blocked = $true
                $failures.Add("run ${run}: $runError")
            }
        }
    }
    $status = 'pass'
    if ($failed) { $status = 'fail' } elseif ($blocked) { $status = 'blocked' }
    return @{ samples = $samples; status = $status; failures = $failures.ToArray() }
}

function Invoke-RenderMeasurement {
    param($Case)
    $samplesMs = @()
    $treeBytes = @()
    $failures = New-Object System.Collections.Generic.List[string]
    $status = 'pass'
    $scratch = Ensure-QualityDirectory (Join-Path $OutputDir 'render-scratch')
    $totalRuns = $matrixWarmup + $Case.repetitions
    for ($run = 0; $run -lt $totalRuns; $run++) {
        $snap = Join-Path $scratch ($Case.id + '.png')
        $tree = Join-Path $scratch ($Case.id + '.tree.json')
        if (Test-Path -LiteralPath $snap) { Remove-Item -LiteralPath $snap -Force }
        if (Test-Path -LiteralPath $tree) { Remove-Item -LiteralPath $tree -Force }
        $arguments = New-LiveArguments $Case
        $arguments += @('--at', '0', '--settle', '--snap', $snap, '--tree', $tree)
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $runResult = Invoke-QualityProcessCheck -FilePath $Exe -ArgumentList $arguments -WorkingDirectory $repoRoot -TimeoutMs $RenderTimeoutMs
        $watch.Stop()
        $ok = ($runResult.exitCode -eq 0) -and (Test-Path -LiteralPath $snap) -and ((Get-Item -LiteralPath $snap).Length -gt 0) -and (Test-Path -LiteralPath $tree) -and ((Get-Item -LiteralPath $tree).Length -gt 0)
        if (-not $ok) {
            $failures.Add("render run $run failed: exit=$($runResult.exitCode) stderr=$($runResult.stderr.Trim())")
            $status = 'fail'
        } else {
            if ($run -ge $matrixWarmup) {
                $samplesMs += $watch.Elapsed.TotalMilliseconds
                $treeBytes += [double](Get-Item -LiteralPath $tree).Length
            }
        }
    }
    return @{ samples = [ordered]@{ renderSettleMs = $samplesMs; treeBytes = $treeBytes }; status = $status; failures = $failures.ToArray() }
}

function Invoke-ScrollMeasurement {
    param($Case)
    $samplesMs = @()
    $failures = New-Object System.Collections.Generic.List[string]
    $session = Start-QualityLive -Case $Case -WindowTimeoutMs $WindowTimeoutMs -ReadyTimeoutMs $ReadyTimeoutMs
    $status = 'pass'
    if (-not [string]::IsNullOrEmpty($session.error)) {
        $closed = Stop-QualityLive -Session $session
        return @{ samples = [ordered]@{ scrollObservedMs = @() }; status = 'blocked'; failures = @($session.error) }
    }
    $fragment = $sceneScrollTargets[$Case.scene]
    if ($null -eq $fragment) { $fragment = 'Message composer' }
    [void](Wait-QualityInteractive -Session $session -Case $Case -ReadyTimeoutMs $ReadyTimeoutMs)
    Start-Sleep -Milliseconds 400
    $target = Get-QualityElementByFragment -Root $session.root -Fragment $fragment
    if ($null -eq $target) {
        $closed = Stop-QualityLive -Session $session
        return @{ samples = [ordered]@{ scrollObservedMs = @() }; status = 'blocked'; failures = @("scroll target '$fragment' not found") }
    }
    $rectWin = New-Object BloodQualityWin32+RECT
    [void][BloodQualityWin32]::GetWindowRect($session.handle, [ref]$rectWin)
    $targetRect = Get-QualityElementRect $target
    $screenX = [int](($rectWin.Left + $rectWin.Right) / 2)
    $screenY = [int](($rectWin.Top + $rectWin.Bottom) / 2)
    if (-not $targetRect.IsEmpty -and $targetRect.Top -ge $rectWin.Top -and $targetRect.Bottom -le $rectWin.Bottom -and $targetRect.Left -ge $rectWin.Left -and $targetRect.Right -le $rectWin.Right) {
        $screenX = [int](($targetRect.Left + $targetRect.Right) / 2)
        $screenY = [int](($targetRect.Top + $targetRect.Bottom) / 2)
    }
    $lParamValue = [int64](($screenY -band 0xffff)) * 65536 + [int64](($screenX -band 0xffff))
    $lParam = [IntPtr]$lParamValue
    $deltaSign = 1
    $observed = 0
    for ($i = 0; $i -lt $InteractionRepetitions; $i++) {
        $beforeEl = Get-QualityElementByFragment -Root $session.root -Fragment $fragment
        if ($null -eq $beforeEl) { break }
        $before = Get-QualityElementRect $beforeEl
        $changed = $false
        $latency = $null
        $attempt = 0
        while ($attempt -lt 2 -and -not $changed) {
            $delta = 120 * $deltaSign
            $wParamValue = [int64](($delta -band 0xffff)) * 65536
            $wParam = [IntPtr]$wParamValue
            $wheelWatch = [System.Diagnostics.Stopwatch]::StartNew()
            [void][BloodQualityWin32]::PostMessage($session.handle, 0x020A, $wParam, $lParam)
            $pollWatch = [System.Diagnostics.Stopwatch]::StartNew()
            while ($pollWatch.ElapsedMilliseconds -lt 750) {
                $afterEl = Get-QualityElementByFragment -Root $session.root -Fragment $fragment
                if ($null -ne $afterEl) {
                    $after = Get-QualityElementRect $afterEl
                    if ([Math]::Abs($after.Left - $before.Left) -gt 0.5 -or [Math]::Abs($after.Top - $before.Top) -gt 0.5) {
                        $changed = $true
                        $latency = $wheelWatch.Elapsed.TotalMilliseconds
                        break
                    }
                }
                Start-Sleep -Milliseconds 4
            }
            $attempt++
            if (-not $changed) { $deltaSign = -$deltaSign }
        }
        if ($changed) {
            $observed++
            $samplesMs += $latency
            Start-Sleep -Milliseconds 20
        } else {
            if ($i -eq 0) { $deltaSign = -$deltaSign }
        }
    }
    $closed = Stop-QualityLive -Session $session
    if (-not $closed.cleanClose -or ($null -ne $closed.exitCode -and $closed.exitCode -ne 0)) {
        $status = 'fail'
        $failures.Add("process close failed: clean=$($closed.cleanClose) exit=$($closed.exitCode)")
    }
    if ($observed -eq 0) {
        $status = 'blocked'
        $failures.Add("scroll target '$fragment' did not move after wheel input")
    } elseif ($observed -lt $InteractionRepetitions) {
        if ($status -eq 'pass') { $status = 'fail' }
        $failures.Add("scroll changed only $observed of $InteractionRepetitions wheel events")
    }
    return @{ samples = [ordered]@{ scrollObservedMs = $samplesMs }; status = $status; failures = $failures.ToArray() }
}

function Invoke-InputMeasurement {
    param($Case)
    $samplesMs = @()
    $failures = New-Object System.Collections.Generic.List[string]
    $session = Start-QualityLive -Case $Case -WindowTimeoutMs $WindowTimeoutMs -ReadyTimeoutMs $ReadyTimeoutMs
    if (-not [string]::IsNullOrEmpty($session.error)) {
        $closed = Stop-QualityLive -Session $session
        return @{ samples = [ordered]@{ inputObservedMs = @() }; status = 'blocked'; failures = @($session.error) }
    }
    [void](Wait-QualityInteractive -Session $session -Case $Case -ReadyTimeoutMs $ReadyTimeoutMs)
    Start-Sleep -Milliseconds 300
    $composer = Get-QualityElementByFragment -Root $session.root -Fragment 'Message composer'
    if ($null -eq $composer) {
        $closed = Stop-QualityLive -Session $session
        return @{ samples = [ordered]@{ inputObservedMs = @() }; status = 'blocked'; failures = @('composer "Message composer" not found') }
    }
    try { $composer.SetFocus() } catch { }
    Start-Sleep -Milliseconds 80
    $valuePattern = $null
    try {
        $valuePattern = $composer.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
    } catch {
        $valuePattern = $null
    }
    if ($null -eq $valuePattern) {
        $closed = Stop-QualityLive -Session $session
        return @{ samples = [ordered]@{ inputObservedMs = @() }; status = 'blocked'; failures = @('composer does not expose UIA ValuePattern') }
    }
    $initialValue = ''
    try { $initialValue = [string]$valuePattern.Current.Value } catch { $initialValue = '' }
    $typed = 'quality'
    $previous = $initialValue
    $observed = 0
    $status = 'pass'
    for ($i = 0; $i -lt $typed.Length; $i++) {
        $code = [int][char]$typed[$i]
        $keyWatch = [System.Diagnostics.Stopwatch]::StartNew()
        [void][BloodQualityWin32]::PostMessage($session.handle, 0x0102, [IntPtr]$code, [IntPtr]1)
        $changed = $false
        while ($keyWatch.ElapsedMilliseconds -lt 750) {
            try {
                $current = [string]$valuePattern.Current.Value
                if ($current -ne $previous) {
                    $changed = $true
                    $samplesMs += $keyWatch.Elapsed.TotalMilliseconds
                    $previous = $current
                    $observed++
                    break
                }
            } catch { break }
            Start-Sleep -Milliseconds 1
        }
        if (-not $changed) {
            $failures.Add("character $i was not observed in composer value")
            break
        }
    }
    $finalValue = $previous
    $closed = Stop-QualityLive -Session $session
    if (-not $closed.cleanClose -or ($null -ne $closed.exitCode -and $closed.exitCode -ne 0)) {
        $status = 'fail'
        $failures.Add("process close failed: clean=$($closed.cleanClose) exit=$($closed.exitCode)")
    }
    if ($observed -eq 0) {
        $status = 'blocked'
    } elseif ($observed -lt $typed.Length) {
        $status = 'fail'
    }
    if ($observed -gt 0) {
        $stats = Get-QualityStats -Samples @($samplesMs | ForEach-Object { [double]$_ })
        if ($stats.p95 -gt $MaxInputP95Ms) {
            $status = 'fail'
            $failures.Add("input p95 $([Math]::Round($stats.p95, 2)) ms exceeds $MaxInputP95Ms ms")
        }
    }
    return @{ samples = [ordered]@{ inputObservedMs = $samplesMs }; status = $status; failures = $failures.ToArray(); inputLengthDelta = ($finalValue.Length - $initialValue.Length) }
}

$results = New-Object System.Collections.Generic.List[object]
$anyFailure = $false
$anyBlocked = $false

foreach ($case in $cases) {
    Write-Output ("PERF case={0} kind={1} scene={2} theme={3} repetitions={4} warmup={5}" -f $case.id, $case.kind, $case.scene, $case.theme, $case.repetitions, $matrixWarmup)
    $record = [ordered]@{
        id = $case.id
        kind = $case.kind
        scene = $case.scene
        theme = $case.theme
        scale = $case.scale
        width = $case.width
        height = $case.height
        repetitions = $case.repetitions
        warmup = $matrixWarmup
        status = 'fail'
        failures = @()
        metrics = [ordered]@{}
    }
    if ($case.kind -eq 'startup') {
        $measure = Invoke-LiveMeasurements -Case $case -MeasureMemory $false -MeasureCpu $false
        $record.status = $measure.status
        $record.failures = $measure.failures
        Add-Metric $record 'firstHandleMs' 'ms' $measure.samples.firstHandleMs
        Add-Metric $record 'firstTreeMs' 'ms' $measure.samples.firstTreeMs
        Add-Metric $record 'firstInteractiveMs' 'ms' $measure.samples.firstInteractiveMs
        if ($measure.samples.firstHandleMs.Count -lt $case.repetitions -or $measure.samples.firstInteractiveMs.Count -lt $case.repetitions) {
            if ($record.status -eq 'pass') { $record.status = 'blocked' }
        }
    } elseif ($case.kind -eq 'memory') {
        $measure = Invoke-LiveMeasurements -Case $case -MeasureMemory $true -MeasureCpu $false
        $record.status = $measure.status
        $record.failures = $measure.failures
        Add-Metric $record 'workingSetBytes' 'bytes' $measure.samples.workingSetBytes
        Add-Metric $record 'peakWorkingSetBytes' 'bytes' $measure.samples.peakWorkingSetBytes
        Add-Metric $record 'privateBytes' 'bytes' $measure.samples.privateBytes
        if ($measure.samples.workingSetBytes.Count -lt $case.repetitions) { if ($record.status -eq 'pass') { $record.status = 'blocked' } }
    } elseif ($case.kind -eq 'cpu') {
        $measure = Invoke-LiveMeasurements -Case $case -MeasureMemory $false -MeasureCpu $true
        $record.status = $measure.status
        $record.failures = @($measure.failures)
        Add-Metric $record 'idleCpuPercent' 'percent' $measure.samples.idleCpuPercent
        Add-Metric $record 'cpuMsPerSec' 'ms/s' $measure.samples.cpuMsPerSec
        if ($measure.samples.idleCpuPercent.Count -gt 0) {
            $cpuStats = $record.metrics['idleCpuPercent'].stats
            if ($cpuStats.p50 -gt $MaxIdleCpuPercent) {
                $record.status = 'fail'
                $record.failures += "idle CPU p50 $([Math]::Round($cpuStats.p50, 3))% exceeds $MaxIdleCpuPercent%"
            }
        } elseif ($record.status -eq 'pass') {
            $record.status = 'blocked'
        }
    } elseif ($case.kind -eq 'render') {
        $measure = Invoke-RenderMeasurement -Case $case
        $record.status = $measure.status
        $record.failures = $measure.failures
        Add-Metric $record 'renderSettleMs' 'ms' $measure.samples.renderSettleMs
        Add-Metric $record 'treeBytes' 'bytes' $measure.samples.treeBytes
    } elseif ($case.kind -eq 'scroll') {
        $measure = Invoke-ScrollMeasurement -Case $case
        $record.status = $measure.status
        $record.failures = $measure.failures
        Add-Metric $record 'scrollObservedMs' 'ms' $measure.samples.scrollObservedMs
    } elseif ($case.kind -eq 'input') {
        $measure = Invoke-InputMeasurement -Case $case
        $record.status = $measure.status
        $record.failures = $measure.failures
        Add-Metric $record 'inputObservedMs' 'ms' $measure.samples.inputObservedMs
        if ($measure.ContainsKey('inputLengthDelta')) { $record['inputLengthDelta'] = $measure.inputLengthDelta }
    } else {
        $record.status = 'fail'
        $record.failures = @("unknown benchmark kind $($case.kind)")
    }
    if ($record.status -eq 'fail') { $anyFailure = $true }
    if ($record.status -eq 'blocked') { $anyBlocked = $true }
    $results.Add([pscustomobject]$record)
    $summary = @()
    foreach ($name in $record.metrics.Keys) {
        $stats = $record.metrics[$name].stats
        $summary += ("{0} p50={1} p95={2}" -f $name, [Math]::Round($stats.p50, 3), [Math]::Round($stats.p95, 3))
    }
    Write-Output ("PERF result={0} {1} {2}" -f $case.id, $record.status, ($summary -join ' '))
    foreach ($failure in $record.failures) { Write-Output ("  - $failure") }
}

$envInfo = Get-QualityEnvironment
$manifest = [ordered]@{
    kind = 'performance-benchmark'
    fixture = $Fixture
    fixtureRevision = $fixtureRevision
    executable = $Exe
    executableBytes = (Get-Item -LiteralPath $Exe).Length
    executableSha256 = (Get-QualitySha256 $Exe)
    environment = $envInfo
    warmup = $matrixWarmup
    minRepetitions = $minRepetitions
    idleCpuWindowMs = $IdleCpuMs
    settleMs = $SettleMs
    maxIdleCpuPercent = $MaxIdleCpuPercent
    maxInputP95Ms = $MaxInputP95Ms
    metricsNote = 'firstHandleMs is process launch to visible window; firstTreeMs is launch to first UI Automation child; firstInteractiveMs is launch to expected named control; renderSettleMs is a full scene flag capture+settle run; scrollObservedMs/inputObservedMs include UI Automation polling overhead.'
    passed = ((-not $anyFailure) -and (-not $anyBlocked))
    blocked = $anyBlocked
    cases = $results.ToArray()
}
$manifestPath = Join-Path $OutputDir 'performance_manifest.json'
Write-QualityJson -Path $manifestPath -Object $manifest

$md = New-Object System.Collections.Generic.List[string]
$md.Add('# Blood Anvil quality benchmark')
$md.Add('')
$md.Add("- Run generated: $($envInfo.generatedAt)")
$md.Add("- Executable: $Exe ($(Split-Path -Leaf $Exe))")
$md.Add("- Executable SHA-256: $($manifest.executableSha256)")
$md.Add("- Executable bytes: $($manifest.executableBytes)")
$md.Add("- Fixture revision: $fixtureRevision")
$md.Add("- OS: $($envInfo.os)")
$md.Add("- CPU: $($envInfo.cpu)")
$md.Add("- GPU: $($envInfo.gpu)")
$md.Add("- DPI: $($envInfo.dpi)")
$md.Add("- Compiler: $($envInfo.compiler)")
$md.Add("- Warmup runs: $matrixWarmup; minimum repetitions: $minRepetitions")
$md.Add("- Idle CPU window: $IdleCpuMs ms; settle window: $SettleMs ms")
$md.Add('')
$md.Add('| Case | Kind | Scene | Theme | Status | Metric | Unit | Samples | p50 | p95 | Max |')
$md.Add('| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |')
foreach ($record in $results) {
    foreach ($name in $record.metrics.Keys) {
        $metric = $record.metrics[$name]
        $stats = $metric.stats
        $md.Add(("| {0} | {1} | {2} | {3} | {4} | {5} | {6} | {7} | {8} | {9} | {10} |" -f $record.id, $record.kind, $record.scene, $record.theme, $record.status, $name, $metric.unit, $stats.count, [Math]::Round($stats.p50, 3), [Math]::Round($stats.p95, 3), [Math]::Round($stats.max, 3)))
    }
}
$md.Add('')
$md.Add('Notes:')
$md.Add('')
$md.Add('- firstHandleMs = launch to visible window handle; firstTreeMs = launch to first UI Automation child; firstInteractiveMs = launch to expected named control (proxy for first presented/interactive frame until host exposes dedicated frame telemetry).')
$md.Add('- renderSettleMs = one complete `--scene ... --at 0 --settle --snap --tree` capture run.')
$md.Add('- scrollObservedMs and inputObservedMs include UI Automation polling overhead and are not raw frame times.')
$md.Add('- Idle CPU percentage is process CPU time delta divided by wall window (one core = 100%).')
$reportPath = Join-Path $OutputDir 'performance_report.md'
Write-QualityUtf8 -Path $reportPath -Text (($md -join [Environment]::NewLine) + [Environment]::NewLine)
Write-Output "PERF manifest written to $manifestPath"
Write-Output "PERF report written to $reportPath"
if ($anyFailure) { exit 1 }
if ($anyBlocked) { exit 2 }
exit 0
