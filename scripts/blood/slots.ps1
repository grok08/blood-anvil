# Call while holding BloodAnvilBuildSlot, or as its explicitly admitted partner.
function Test-BloodHeadroom {
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        return ($os.FreePhysicalMemory -ge 2816KB -and $os.FreeVirtualMemory -ge 3584KB)
    } catch { return $false }
}

function Invoke-BloodLaneCompiler($BasePath, $Action, [string[]]$Options, $RootPath) {
    $legacy = [Threading.Mutex]::new($false,'BloodAnvilBuildSlot')
    $partner = [Threading.Mutex]::new($false,'BloodAnvilCheckPartner')
    $offer = [Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::AutoReset,'BloodAnvilCheckOffer')
    $oldTemp = $env:TEMP
    $oldTmp = $env:TMP
    $primary = $false
    $second = $false
    $advertised = $false
    $marker = Join-Path $RootPath 'target/blood-check/parallel-v1.ok'
    $eligible = $Action -eq 'check' -and !$Options.Count -and (Test-Path -LiteralPath $marker)
    $recordPath = Join-Path $BasePath 'verification.txt'
    try {
        if ($eligible) {
            try { $primary = [Threading.WaitHandle]::WaitAny([Threading.WaitHandle[]]@($legacy,$offer)) -eq 0 }
            catch [Threading.AbandonedMutexException] { $primary = $true; $eligible = $false }
            if (!$primary) {
                try { $second = $partner.WaitOne(0) } catch [Threading.AbandonedMutexException] { $second = $true }
                if ($second) {
                    # The primary resets its invitation before draining this mutex.
                    $active = [Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,'BloodAnvilCheckActive')
                    try { $valid = $active.WaitOne(0) -and (Test-BloodHeadroom) } finally { $active.Dispose() }
                    if (!$valid) { $partner.ReleaseMutex(); $second = $false }
                }
            }
        }
        if (!$second -and !$primary) {
            try { $primary = $legacy.WaitOne() } catch [Threading.AbandonedMutexException] { $primary = $true; $eligible = $false }
        }
        $params = @($Action) + @($Options)
        if ($eligible -and ($second -or (Test-BloodHeadroom))) {
            $db = Join-Path $BasePath 'check-db'
            $scratch = Join-Path $BasePath 'scratch'
            [IO.Directory]::CreateDirectory($scratch) | Out-Null
            $env:TEMP = $env:TMP = $scratch
            $params = @('--db',$db,'--frozen','check')
            if ($primary) {
                $active = [Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,'BloodAnvilCheckActive')
                $advertised = $true
                $null = $active.Set()
                $null = $offer.Set()
            }
        }
        "started $(Get-Date -Format o) partner=$second args=$params" | Add-Content $recordPath
        $previous = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            & blood @params 2>&1 | ForEach-Object { $_.ToString() } | Tee-Object -FilePath (Join-Path $BasePath 'compiler.log')
            $result = $LASTEXITCODE
        } finally { $ErrorActionPreference = $previous }
        "exit=$result $(Get-Date -Format o)" | Add-Content $recordPath
        $script:LASTEXITCODE = $result
    } finally {
        $env:TEMP = $oldTemp
        $env:TMP = $oldTmp
        if ($advertised) {
            $null = $active.Reset()
            $null = $offer.Reset()
            try { $null = $partner.WaitOne() } catch [Threading.AbandonedMutexException] {}
            $partner.ReleaseMutex()
            $active.Dispose()
        }
        if ($second) { $partner.ReleaseMutex() }
        if ($primary) { $legacy.ReleaseMutex() }
        $offer.Dispose()
        $partner.Dispose()
        $legacy.Dispose()
    }
}
