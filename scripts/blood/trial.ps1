# One-time opt-in trial. Hold the original gate until BOTH children exit.
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/preflight.ps1"
if ($LASTEXITCODE) { throw 'Preflight failed' }
. "$PSScriptRoot/slots.ps1"
$root = $PWD.Path
$tool = Join-Path $root 'target/blood-check/bin/blood.exe'
$trial = Join-Path $root ('target/blood-check/runs/trial-' + [guid]::NewGuid().ToString('N'))
$marker = Join-Path $root 'target/blood-check/parallel-v1.ok'
$gate = [Threading.Mutex]::new($false,'BloodAnvilBuildSlot')
$children = @()
$held = $false
foreach ($name in 'schema','services') {
    $dir = Join-Path $trial $name
    foreach ($rel in 'src/contracts',"src/$name","tests/$name",'package.blood','package.lock') {
        $dest = Join-Path $dir "app/$rel"
        [IO.Directory]::CreateDirectory((Split-Path $dest)) | Out-Null
        Copy-Item -LiteralPath "apps/desktop-blood/$rel" -Destination $dest -Recurse
    }
    "namespace anvil.main`npub fn main() -> u8 { 0 }" | Set-Content -Encoding ascii "$dir/app/test_entry.blood"
    [IO.Directory]::CreateDirectory("$dir/tmp") | Out-Null
}
"Trial $trial waiting for exclusive gate"
$oldTemp = $env:TEMP
$oldTmp = $env:TMP
try {
    try { $held = $gate.WaitOne() } catch [Threading.AbandonedMutexException] { $held = $true }
    if (!(Test-BloodHeadroom)) { Get-CimInstance Win32_OperatingSystem | Format-List FreePhysicalMemory,FreeVirtualMemory; 'Pressure: serial mode retained'; exit 2 }
    $memory = Get-CimInstance Win32_OperatingSystem
    $low = $memory.FreePhysicalMemory
    $commit = $memory.FreeVirtualMemory
    foreach ($name in 'schema','services') {
        $dir = Join-Path $trial $name
        $env:TEMP = $env:TMP = "$dir/tmp"
        $children += Start-Process -WindowStyle Hidden -FilePath $tool -WorkingDirectory "$dir/app" -ArgumentList '--db ../db --frozen check' -RedirectStandardOutput "$dir/out.txt" -RedirectStandardError "$dir/err.txt" -PassThru
        $null = $children[-1].Handle
    }
    $peak = 0
    $both = $false
    do {
        $live = @($children | Where-Object { !$_.HasExited })
        if ($live.Count -eq 2) { $both = $true }
        $sum = 0
        foreach ($child in $live) { $child.Refresh(); $sum += $child.WorkingSet64 }
        $peak = [math]::Max([long]$peak,[long]$sum)
        $m = Get-CimInstance Win32_OperatingSystem
        $low = [math]::Min($low,$m.FreePhysicalMemory)
        $commit = [math]::Min($commit,$m.FreeVirtualMemory)
        if ($live.Count) { Start-Sleep -Milliseconds 250 }
    } while ($live.Count)
    $passed = $both -and $low -ge 1MB -and $commit -ge 2MB
    foreach ($name in 'schema','services') {
        $dir = Join-Path $trial $name
        Get-Content "$dir/out.txt","$dir/err.txt" | Select-Object -First 5
        if (!(Select-String 'ok: check' "$dir/out.txt","$dir/err.txt" -Quiet) -or !(Test-Path "$dir/db")) { $passed = $false }
    }
    foreach ($child in $children) {
        $child.WaitForExit()
        if ($child.ExitCode -ne 0) { $passed = $false }
        "pid=$($child.Id) start=$($child.StartTime.ToString('o')) end=$($child.ExitTime.ToString('o')) exit=$($child.ExitCode)"
    }
    "overlap=$both peakBytes=$peak minFreeKiB=$low minCommitKiB=$commit enabled=$passed" | Tee-Object "$trial/result.txt"
    if ($passed) { $trial | Set-Content -Encoding ascii $marker } else { exit 1 }
} finally {
    foreach ($child in $children) { $child.WaitForExit() }
    $env:TEMP = $oldTemp
    $env:TMP = $oldTmp
    if ($held) { $gate.ReleaseMutex() }
    $gate.Dispose()
}
