# Live Windows UI Automation audit for the quality scenes (task 11.02).
# Launches the integrated executable for each fixture scene, verifies the live
# automation tree against fixtures/quality/uia_expectations.txt, records the
# complete tree and closes the owned process cleanly.
param(
    [string]$Exe = '',
    [string]$Scene = '',
    [string]$Fixture = '',
    [string]$OutputDir = '',
    [string[]]$ExtraArgs = @(),
    [int]$WindowTimeoutMs = 20000,
    [int]$TreeTimeoutMs = 8000,
    [switch]$AllowMissing
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'quality_common.ps1')

if ([string]::IsNullOrWhiteSpace($Exe)) { $Exe = Join-Path (Get-QualityRepoRoot) 'target\blood-check\anvil-blood.exe' }
if ([string]::IsNullOrWhiteSpace($Fixture)) { $Fixture = Join-Path (Get-QualityFixtureRoot) 'uia_expectations.txt' }
if ([string]::IsNullOrWhiteSpace($OutputDir)) { $OutputDir = Join-Path (Get-QualityDefaultOutputRoot) 'uia' }
$OutputDir = Ensure-QualityDirectory $OutputDir

if (-not (Test-Path -LiteralPath $Exe)) {
    if ($AllowMissing) {
        Write-Output "BLOCKED: executable not found at $Exe"
        exit 2
    }
    throw "Executable not found: $Exe"
}
$Exe = (Resolve-Path -LiteralPath $Exe).Path
$fixtureData = Read-QualityPipeFixture -Path $Fixture -ExpectedFields 6
$expectations = foreach ($row in $fixtureData.rows) {
    [pscustomobject]@{
        id = $row.fields[0]
        scene = $row.fields[1]
        name = $row.fields[2]
        invokable = ($row.fields[3] -eq 'true')
        focusable = ($row.fields[4] -eq 'true')
        notes = $row.fields[5]
    }
}

$scenes = @()
if (-not [string]::IsNullOrWhiteSpace($Scene)) {
    $scenes = @($Scene)
} else {
    $scenes = @($expectations | Select-Object -ExpandProperty scene -Unique)
}

$results = New-Object System.Collections.Generic.List[object]
$anyFailure = $false
$exitCode = 0
$envInfo = Get-QualityEnvironment

foreach ($sceneName in $scenes) {
    $sceneExpectations = @($expectations | Where-Object { $_.scene -eq $sceneName })
    $failureMessages = New-Object System.Collections.Generic.List[string]
    $tree = New-Object System.Collections.Generic.List[object]
    $process = $null
    $handle = [IntPtr]::Zero
    $windowMs = $null
    $cleanClose = $false
    $exit = $null
    $rootName = ''
    try {
        $arguments = @('--scene', $sceneName) + $ExtraArgs
        $startWatch = [System.Diagnostics.Stopwatch]::StartNew()
        $process = Start-Process -FilePath $Exe -ArgumentList (Format-QualityArguments $arguments) -PassThru
        $windowInfo = Wait-QualityProcessWindow -Process $process -TimeoutMs $WindowTimeoutMs
        $handle = $windowInfo.handle
        $windowMs = $windowInfo.ms
        if ($handle -eq [IntPtr]::Zero) {
            if ($process.HasExited) {
                $failureMessages.Add("window not found: process exited with code $($process.ExitCode)")
            } else {
                $failureMessages.Add("window not found within $WindowTimeoutMs ms")
            }
        } else {
            [void][BloodQualityWin32]::ShowWindowAsync($handle, 4)
            $root = Get-QualityRootElement -Handle $handle -TimeoutMs $TreeTimeoutMs
            if ($null -eq $root) {
                $failureMessages.Add('AutomationElement.FromHandle returned null')
            } else {
                try { $rootName = [string]$root.Current.Name } catch { $rootName = '' }
                $treeWatch = [System.Diagnostics.Stopwatch]::StartNew()
                while ($treeWatch.ElapsedMilliseconds -lt $TreeTimeoutMs) {
                    $elements = Get-QualityElements $root
                    if ($elements.Count -gt 0) { break }
                    Start-Sleep -Milliseconds 100
                }
                $elements = Get-QualityElements $root
                foreach ($element in $elements) {
                    try {
                        $name = Get-QualityElementName $element
                        $type = ''
                        try { $type = $element.Current.ControlType.ProgrammaticName.Replace('ControlType.', '') } catch { }
                        $rect = Get-QualityElementRect $element
                        $patterns = @()
                        try {
                            foreach ($p in $element.GetSupportedPatterns()) { $patterns += $p.ProgrammaticName.Replace('PatternIdentifiers.', '').Replace('Pattern', '') }
                        } catch { }
                        $tree.Add([ordered]@{
                            name = $name
                            controlType = $type
                            enabled = [bool]$element.Current.IsEnabled
                            focusable = [bool]$element.Current.IsKeyboardFocusable
                            offscreen = [bool]$element.Current.IsOffscreen
                            hasFocus = [bool]$element.Current.HasKeyboardFocus
                            left = [Math]::Round($rect.Left, 1)
                            top = [Math]::Round($rect.Top, 1)
                            width = [Math]::Round($rect.Width, 1)
                            height = [Math]::Round($rect.Height, 1)
                            patterns = $patterns
                        })
                    } catch {
                        # Ignore transient nodes that disappear while walking.
                    }
                }
                $recorded = New-Object System.Collections.Generic.List[object]
                foreach ($expectation in $sceneExpectations) {
                    $element = Get-QualityElementByFragment -Root $root -Fragment $expectation.name
                    if ($null -eq $element) {
                        $failureMessages.Add("missing UIA expectation $($expectation.id): name contains '$($expectation.name)'")
                        $recorded.Add([ordered]@{ id = $expectation.id; scene = $sceneName; name = $expectation.name; found = $false; passed = $false; detail = 'not found' })
                        continue
                    }
                    $passed = $true
                    $details = New-Object System.Collections.Generic.List[string]
                    try {
                        $enabled = [bool]$element.Current.IsEnabled
                        $focusable = [bool]$element.Current.IsKeyboardFocusable
                        $offscreen = [bool]$element.Current.IsOffscreen
                        if (-not $enabled) { $passed = $false; $details.Add('disabled') }
                        if ($offscreen) { $passed = $false; $details.Add('offscreen') }
                        if ($expectation.focusable -and -not $focusable) { $passed = $false; $details.Add('not focusable') }
                        if ($expectation.invokable) {
                            $hasPattern = $false
                            try {
                                $invoke = $element.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
                                if ($null -ne $invoke) { $hasPattern = $true }
                            } catch { $hasPattern = $false }
                            if (-not $hasPattern) { $passed = $false; $details.Add('no InvokePattern') }
                        }
                    } catch {
                        $passed = $false
                        $details.Add("provider error: $($_.Exception.Message)")
                    }
                    if (-not $passed) {
                        $failureMessages.Add("UIA expectation $($expectation.id) failed: $($details -join ', ')")
                    }
                    $recorded.Add([ordered]@{ id = $expectation.id; scene = $sceneName; name = $expectation.name; found = $true; passed = $passed; detail = ($details -join ', ') })
                }
                $sceneExpectationReport = $recorded.ToArray()

                $unnamedFocusable = @($tree.ToArray() | Where-Object { $_.focusable -and -not $_.offscreen -and (-not $_.name -or $_.name.Trim().Length -eq 0) })
                if ($unnamedFocusable.Count -gt 0) {
                    $failureMessages.Add("$($unnamedFocusable.Count) focusable visible element(s) have no accessible name")
                }
                $treePath = Join-Path $OutputDir ("uia_$sceneName.json")
                Write-QualityJson -Path $treePath -Object ([ordered]@{
                    scene = $sceneName
                    executable = $Exe
                    processId = $process.Id
                    windowHandle = $handle.ToInt64()
                    windowFoundMs = $windowMs
                    rootName = $rootName
                    elements = $tree.ToArray()
                    expectations = $sceneExpectationReport
                    failures = $failureMessages.ToArray()
                })
            }
        }
    } catch {
        $failureMessages.Add($_.Exception.Message)
    } finally {
        if ($null -ne $process) {
            $cleanClose = Close-QualityProcess -Process $process -GracefulMs 5000
            $exit = $process.ExitCode
            if (-not $cleanClose) { $failureMessages.Add('process did not close gracefully') }
            if ($null -ne $exit -and $exit -ne 0) { $failureMessages.Add("process exit code $exit") }
            try { $process.Dispose() } catch { }
        }
    }
    $passedScene = ($failureMessages.Count -eq 0)
    if (-not $passedScene) { $anyFailure = $true }
    $results.Add([ordered]@{
        scene = $sceneName
        passed = $passedScene
        windowFoundMs = $windowMs
        rootName = $rootName
        elementCount = $tree.Count
        expectations = @($sceneExpectations | ForEach-Object { $_.id })
        failures = $failureMessages.ToArray()
        cleanClose = $cleanClose
        exitCode = $exit
        treePath = (Join-Path $OutputDir "uia_$sceneName.json")
    })
    Write-Output ("UIA scene={0} passed={1} elements={2} windowMs={3} failures={4}" -f $sceneName, $passedScene, $tree.Count, $windowMs, $failureMessages.Count)
    foreach ($failure in $failureMessages) { Write-Output ("  - $failure") }
}

$summary = [ordered]@{
    kind = 'uia-audit'
    fixture = $Fixture
    executable = $Exe
    executableSha256 = (Get-QualitySha256 $Exe)
    environment = $envInfo
    scenes = $results.ToArray()
    passed = (-not $anyFailure)
}
$summaryPath = Join-Path $OutputDir 'uia_summary.json'
Write-QualityJson -Path $summaryPath -Object $summary
Write-Output "UIA summary written to $summaryPath"
if ($anyFailure) { $exitCode = 1 }
exit $exitCode
