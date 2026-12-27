# Repeatable verification entry point for the Blood rewrite.
# Runs the compile gate, the full Blood test suite, and the executable build
# through the serialized build slot, then reports each exit status.
# Usage: ./scripts/blood/verify.ps1            (full gate)
#        ./scripts/blood/verify.ps1 -Quick     (check + tests only)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$quick = $args -contains '-Quick'
Set-Location $root
& ./scripts/blood/preflight.ps1
if ($LASTEXITCODE -ne 0) { Write-Error 'preflight failed'; exit 1 }
Write-Output "== blood check =="
& ./scripts/blood/run.ps1 check --integrated
$check = $LASTEXITCODE
Write-Output "check exit: $check"
Write-Output "== blood test =="
& ./scripts/blood/run.ps1 test --integrated
$test = $LASTEXITCODE
Write-Output "test exit: $test"
$build = 0
if (-not $quick) {
    Write-Output "== blood build =="
    & ./scripts/blood/run.ps1 build -o "..\..\target\blood-check\anvil-blood.exe"
    $build = $LASTEXITCODE
    Write-Output "build exit: $build"
}
if ($check -ne 0 -or $test -ne 0 -or $build -ne 0) { exit 1 }
Write-Output 'verify: ok'
