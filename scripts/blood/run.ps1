# Lead-provided Blood entry point. Serializes every compiler invocation behind one
# named build slot, loads the Visual Studio developer environment for the SDK
# and MSVC CRT, and runs Blood from apps/desktop-blood with the pinned tools.
#
# Usage (from the repository root):
#   ./scripts/blood/run.ps1 check src/host
#   ./scripts/blood/run.ps1 test tests/host
#   ./scripts/blood/run.ps1 build -o "..\..\target\blood-check\anvil-blood.exe"
#   ./scripts/blood/run.ps1 pkg lock --offline
# Arguments are intentionally taken from $args so native-style flags such as
# -o, -k and --list reach Blood unchanged.
$ErrorActionPreference = 'Stop'
if ($args.Count -lt 1) { Write-Error 'usage: run.ps1 <check|test|build|run|lint|map|show|pkg> [args...]'; exit 64 }
$Verb = [string]$args[0]
$Rest = @()
if ($args.Count -gt 1) { $Rest = @($args[1..($args.Count - 1)]) }
if ($Verb -in 'test','check') {
    if ($Rest.Count -and $Rest[0] -eq '--integrated') {
        $Rest = @($Rest | Select-Object -Skip 1)
    } else {
        $paths = @($Rest | Where-Object { $_ -match '^(?:\.[\\/])?(tests|src)[\\/]' })
        if ($paths.Count -ne 1 -or $paths[0] -match '\.\.' -or $paths[0] -notmatch '^(?:\.[\\/])?(tests|src)[\\/]([a-z]+)(?:[\\/]|$)') {
            throw 'Worker command requires tests/<lane> or src/<lane>. Only lead may use --integrated.'
        }
        $lane = $Matches[2]
        if ($Verb -eq 'check') { $Rest = @($Rest | Where-Object { $_ -ne $paths[0] }) }
        & "$PSScriptRoot/lane.ps1" -Lane $lane -Verb $Verb -Filters $Rest
        exit $LASTEXITCODE
    }
}
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$vs = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\Common7\Tools\Launch-VsDevShell.ps1'
if (-not (Test-Path -LiteralPath $vs)) { Write-Error "Visual Studio developer shell not found: $vs"; exit 70 }
& $vs -Arch amd64 -HostArch amd64 -SkipAutomaticLocation | Out-Null
$env:Path = "$root\target\blood-check\bin;$root\target\blood-check\llvm\bin;$env:Path"
$app = Join-Path $root 'apps\desktop-blood'
$mutex = New-Object System.Threading.Mutex($false, 'BloodAnvilBuildSlot')
$held = $false
$code = 1
try {
    try {
        $held = $mutex.WaitOne([TimeSpan]::FromMinutes(30))
    } catch [System.Threading.AbandonedMutexException] {
        $held = $true
    }
    if (-not $held) { Write-Error 'Timed out waiting for the Blood build slot'; exit 75 }
    Push-Location $app
    try {
        $all = @($Verb)
        if ($Rest.Count -gt 0) { $all += $Rest }
        $old = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        & blood @all 2>&1 | ForEach-Object { $_.ToString() }
        $code = $LASTEXITCODE
        $ErrorActionPreference = $old
    } finally {
        Pop-Location
    }
} finally {
    if ($held) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
exit $code
