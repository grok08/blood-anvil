# Mandatory isolated worker snapshot. No Git operations or linked checkouts.
# Example: ./scripts/blood/lane.ps1 transport -Dependencies schema
param(
    [Parameter(Mandatory)][string]$Lane,
    [string[]]$Dependencies = @(),
    [ValidateSet('check','test')][string]$Verb = 'test',
    [string[]]$Filters = @(),
    [switch]$PlanOnly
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
# Follow actual namespace references, including transitive implementation
# references. Integration prerequisites with no source reference stay out.
$seen = @{}
function Add-BloodModule([string]$Name) {
    if ($seen.ContainsKey($Name)) { return }
    $seen[$Name] = $true
    $dir = if ($Name -eq 'lead') { 'kernel' } else { $Name }
    Copy-BloodInput "src/$dir"
    Copy-BloodInput "fixtures/$Name"
    $dirs = @("$app/src/$dir")
    if ($Name -eq $Lane) { $dirs += "$app/tests/$Lane" }
    foreach ($folder in $dirs) {
        if (!(Test-Path -LiteralPath $folder)) { continue }
        foreach ($file in Get-ChildItem -LiteralPath $folder -Recurse -Filter *.blood) {
            $code = [IO.File]::ReadAllText($file.FullName) -replace '(?m)//.*$', ''
            foreach ($ref in [regex]::Matches($code,'\banvil\.([a-z]+)\b')) {
                $dep = $ref.Groups[1].Value
                if ($dep -cin $allowed) { Add-BloodModule $dep }
            }
        }
    }
}
foreach ($name in @($Lane) + $Dependencies) { Add-BloodModule $name }
if (!$seen.ContainsKey('lead')) {
    "namespace anvil.main`npub fn main() -> u8 { 0 }" | Set-Content -Encoding ascii "$app/test_entry.blood"
}
if ($Verb -eq 'test' -and !$Filters.Count) { $Filters = @("tests/$Lane") }
Write-Output "Isolation $Lane [$($seen.Keys -join ',')] $Verb $Filters"
if ($PlanOnly) { return }

$fixtures = 'apps/desktop/crates/anvil-client/tests/fixtures'
$dest = Join-Path $base $fixtures
[IO.Directory]::CreateDirectory((Split-Path -Parent $dest)) | Out-Null
Copy-Item -LiteralPath $fixtures -Destination $dest -Recurse
$record = Join-Path $base 'verification.txt'
"$Lane $Verb $Filters modules=$($seen.Keys -join ',') queued" | Set-Content -Encoding ascii $record
Write-Output "Isolated $Verb snapshot $app"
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
        "started $(Get-Date -Format o)" | Add-Content $record
        $log = Join-Path $base 'compiler.log'
        $previous = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            & blood $Verb @Filters 2>&1 | ForEach-Object { $_.ToString() } |
                Tee-Object -FilePath $log
            $result = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $previous
        }
        "exit=$result $(Get-Date -Format o)" | Add-Content $record
    } finally { Pop-Location }
} finally {
    if ($held) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
exit $result
