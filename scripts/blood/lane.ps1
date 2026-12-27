# Optional isolated test snapshot. No Git operations or linked checkouts.
# Example: ./scripts/blood/lane.ps1 transport -Dependencies schema
param(
    [Parameter(Mandatory)][string]$Lane,
    [string[]]$Dependencies = @()
)
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/preflight.ps1"
if ($LASTEXITCODE -ne 0) { throw 'Preflight failed' }
$allowed = 'host schema transport runtime shell composer chat rich answers history memory files artifacts services preferences compare quality release lead' -split ' '
foreach ($name in @($Lane) + $Dependencies) {
    if ($name -cnotin $allowed) { throw "Unknown lane $name" }
}
$source = Join-Path $PWD 'apps/desktop-blood'
$base = Join-Path $PWD ('target/blood-check/runs/lane-' + [guid]::NewGuid().ToString('N'))
$app = Join-Path $base 'apps/desktop-blood'
function Copy-BloodInput([string]$Relative) {
    $from = Join-Path $source $Relative
    if (!(Test-Path -LiteralPath $from)) { return }
    $item = Get-Item -LiteralPath $from
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Redirected input $Relative" }
    if ($item.PSIsContainer) {
        foreach ($child in Get-ChildItem -LiteralPath $from -Force) {
            Copy-BloodInput "$Relative/$($child.Name)"
        }
    } else {
        $to = Join-Path $app $Relative
        [IO.Directory]::CreateDirectory((Split-Path -Parent $to)) | Out-Null
        Copy-Item -LiteralPath $from -Destination $to
    }
}
foreach ($part in 'package.blood','package.lock','src/contracts',"tests/$Lane","fixtures/$Lane") {
    Copy-BloodInput $part
}
foreach ($name in @($Lane) + $Dependencies) {
    if ($name -eq 'lead') { Copy-BloodInput 'src/kernel' }
    else { Copy-BloodInput "src/$name" }
}
if ($Lane -ne 'lead') {
    # Test compilation needs a valid package entry without the integrated kernel.
    Copy-BloodInput 'src/kernel/main.blood'
}
$fixtures = 'apps/desktop/crates/anvil-client/tests/fixtures'
$dest = Join-Path $base $fixtures
[IO.Directory]::CreateDirectory((Split-Path -Parent $dest)) | Out-Null
Copy-Item -LiteralPath $fixtures -Destination $dest -Recurse
Write-Output "Isolated test snapshot $app"
$vs = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\Common7\Tools\Launch-VsDevShell.ps1'
& $vs -Arch amd64 -HostArch amd64 -SkipAutomaticLocation | Out-Null
$env:Path = "$PWD\target\blood-check\bin;$PWD\target\blood-check\llvm\bin;$env:Path"
$mutex = New-Object System.Threading.Mutex($false, 'BloodAnvilBuildSlot')
$held = $false
try {
    try { $held = $mutex.WaitOne([TimeSpan]::FromMinutes(30)) }
    catch [System.Threading.AbandonedMutexException] { $held = $true }
    if (!$held) { throw 'Build slot timeout' }
    Push-Location $app
    try {
        & blood test "tests/$Lane"
        $result = $LASTEXITCODE
    } finally { Pop-Location }
} finally {
    if ($held) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
exit $result
