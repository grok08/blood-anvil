# Orchestrates the quality lane live harnesses against one integrated executable.
# Usage (from repository root):
#   pwsh -File apps/desktop-blood/tests/quality/tools/run_quality.ps1 -Exe target/blood-check/anvil-blood.exe
# Exits 0 only when every automated harness passes and manual evidence is supplied.
# Without an executable or manual screen-reader evidence it exits 2 (blocked).
param(
    [string]$Exe = '',
    [string]$OutputDir = '',
    [string[]]$ExtraArgs = @(),
    [string]$ManualEvidenceFile = '',
    [switch]$UpdateVisualBaseline,
    [switch]$SkipUia,
    [switch]$SkipVisual,
    [switch]$SkipPerformance,
    [switch]$AllowMissing
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'quality_common.ps1')

if ([string]::IsNullOrWhiteSpace($Exe)) { $Exe = Join-Path (Get-QualityRepoRoot) 'target\blood-check\anvil-blood.exe' }
if ([string]::IsNullOrWhiteSpace($OutputDir)) { $OutputDir = Get-QualityDefaultOutputRoot }
$OutputDir = Ensure-QualityDirectory $OutputDir
$exeExists = Test-Path -LiteralPath $Exe
$results = [ordered]@{}
$blocked = $false
$failed = $false

if (-not $exeExists) { Write-Output "BLOCKED: integrated executable not found at $Exe" }

if ($exeExists -and -not $SkipUia) {
    Write-Output '== quality step: uia =='
    $uiaParams = @{ Exe = $Exe; OutputDir = (Join-Path $OutputDir 'uia') }
    if ($ExtraArgs.Count -gt 0) { $uiaParams['ExtraArgs'] = $ExtraArgs }
    & (Join-Path $PSScriptRoot 'uia_audit.ps1') @uiaParams
    $code = $LASTEXITCODE
    Write-Output "== quality step: uia exit=$code =="
    if ($code -eq 1) { $failed = $true } elseif ($code -ne 0) { $blocked = $true }
    $results['uia'] = $code
}
if ($exeExists -and -not $SkipVisual) {
    Write-Output '== quality step: visual =='
    $visualParams = @{ Exe = $Exe; OutputDir = (Join-Path $OutputDir 'visual') }
    if ($ExtraArgs.Count -gt 0) { $visualParams['ExtraArgs'] = $ExtraArgs }
    if ($UpdateVisualBaseline) { $visualParams['UpdateBaseline'] = $true }
    & (Join-Path $PSScriptRoot 'visual_regression.ps1') @visualParams
    $code = $LASTEXITCODE
    Write-Output "== quality step: visual exit=$code =="
    if ($code -eq 1) { $failed = $true } elseif ($code -ne 0) { $blocked = $true }
    $results['visual'] = $code
}
if ($exeExists -and -not $SkipPerformance) {
    Write-Output '== quality step: performance =='
    $perfParams = @{ Exe = $Exe; OutputDir = (Join-Path $OutputDir 'performance') }
    if ($ExtraArgs.Count -gt 0) { $perfParams['ExtraArgs'] = $ExtraArgs }
    & (Join-Path $PSScriptRoot 'performance.ps1') @perfParams
    $code = $LASTEXITCODE
    Write-Output "== quality step: performance exit=$code =="
    if ($code -eq 1) { $failed = $true } elseif ($code -ne 0) { $blocked = $true }
    $results['performance'] = $code
}
Write-Output '== quality step: manual =='
if ([string]::IsNullOrWhiteSpace($ManualEvidenceFile)) {
    & (Join-Path $PSScriptRoot 'manual_evidence.ps1') -OutputDir (Join-Path $OutputDir 'manual')
} else {
    & (Join-Path $PSScriptRoot 'manual_evidence.ps1') -OutputDir (Join-Path $OutputDir 'manual') -EvidenceFile $ManualEvidenceFile
}
$code = $LASTEXITCODE
Write-Output "== quality step: manual exit=$code =="
if ($code -eq 1) { $failed = $true } elseif ($code -ne 0) { $blocked = $true }
$results['manual'] = $code

$summary = [ordered]@{
    kind = 'quality-run'
    executable = $Exe
    executablePresent = $exeExists
    outputDir = $OutputDir
    steps = $results
    failed = $failed
    blocked = $blocked
    passed = ((-not $failed) -and (-not $blocked) -and $exeExists)
}
$summaryPath = Join-Path $OutputDir 'quality_run.json'
Write-QualityJson -Path $summaryPath -Object $summary
Write-Output "Quality run summary written to $summaryPath"
if ($failed) { exit 1 }
if ($blocked -or -not $exeExists) { exit 2 }
exit 0
