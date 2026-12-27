# Ad-hoc live Windows UI Automation probe for manual evidence and smoke checks.
# Launches the executable in one deterministic scene, performs one action and
# closes the owned process cleanly. No network, profile or user data is used.
param(
    [string]$Exe = '',
    [Parameter(Mandatory = $true)][string]$Scene,
    [ValidateSet('dump', 'screenshot', 'invoke', 'focus')][string]$Action = 'dump',
    [string]$Name = '',
    [string]$Out = '',
    [string[]]$ExtraArgs = @(),
    [int]$WindowTimeoutMs = 15000,
    [int]$TreeTimeoutMs = 8000
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'quality_common.ps1')
Add-Type -AssemblyName System.Drawing

if ([string]::IsNullOrWhiteSpace($Exe)) { $Exe = Join-Path (Get-QualityRepoRoot) 'target\blood-check\anvil-blood.exe' }
if (-not (Test-Path -LiteralPath $Exe)) { throw "Executable not found: $Exe" }
$Exe = (Resolve-Path -LiteralPath $Exe).Path
$repoRoot = Get-QualityRepoRoot
$process = $null
$handle = [IntPtr]::Zero
$exitCode = 0
try {
    $arguments = @('--scene', $Scene) + $ExtraArgs
    $process = Start-Process -FilePath $Exe -ArgumentList (Format-QualityArguments $arguments) -WorkingDirectory $repoRoot -PassThru
    $windowInfo = Wait-QualityProcessWindow -Process $process -TimeoutMs $WindowTimeoutMs
    $handle = $windowInfo.handle
    if ($handle -eq [IntPtr]::Zero) { throw "Window not found for scene $Scene within $WindowTimeoutMs ms" }
    [void][BloodQualityWin32]::ShowWindowAsync($handle, 5)
    [void][BloodQualityWin32]::SetForegroundWindow($handle)
    $root = Get-QualityRootElement -Handle $handle -TimeoutMs $TreeTimeoutMs
    if ($null -eq $root) { throw 'AutomationElement.FromHandle returned null' }
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($watch.ElapsedMilliseconds -lt $TreeTimeoutMs) {
        $elements = Get-QualityElements $root
        if ($elements.Count -gt 0) { break }
        Start-Sleep -Milliseconds 50
    }

    if ($Action -eq 'dump') {
        $lines = New-Object System.Collections.Generic.List[string]
        $lines.Add("Window`t$([string]$root.Current.Name)`ttrue")
        foreach ($element in (Get-QualityElements $root)) {
            try {
                $name = (Get-QualityElementName $element) -replace '[\t\r\n]+', ' '
                $type = ''
                try { $type = $element.Current.ControlType.ProgrammaticName.Replace('ControlType.', '') } catch { }
                $rect = Get-QualityElementRect $element
                $line = "{0}`t{1}`tenabled={2}`tfocusable={3}`toffscreen={4}`tfocus={5}`trect={6},{7},{8},{9}" -f $type, $name, [bool]$element.Current.IsEnabled, [bool]$element.Current.IsKeyboardFocusable, [bool]$element.Current.IsOffscreen, [bool]$element.Current.HasKeyboardFocus, [Math]::Round($rect.Left, 1), [Math]::Round($rect.Top, 1), [Math]::Round($rect.Width, 1), [Math]::Round($rect.Height, 1)
                $lines.Add($line)
            } catch { }
        }
        $text = ($lines -join [Environment]::NewLine) + [Environment]::NewLine
        if ([string]::IsNullOrWhiteSpace($Out)) { Write-Output $text.TrimEnd() } else { Write-QualityUtf8 -Path $Out -Text $text; Write-Output "tree written to $Out ($($lines.Count) lines)" }
    } elseif ($Action -eq 'screenshot') {
        if ([string]::IsNullOrWhiteSpace($Out)) { throw 'screenshot requires -Out' }
        $rect = New-Object BloodQualityWin32+RECT
        [void][BloodQualityWin32]::GetWindowRect($handle, [ref]$rect)
        $width = [Math]::Max(1, $rect.Right - $rect.Left)
        $height = [Math]::Max(1, $rect.Bottom - $rect.Top)
        $bitmap = New-Object System.Drawing.Bitmap $width, $height
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        $hdc = $graphics.GetHdc()
        $ok = [BloodQualityWin32]::PrintWindow($handle, $hdc, 2)
        if (-not $ok) { $ok = [BloodQualityWin32]::PrintWindow($handle, $hdc, 0) }
        $graphics.ReleaseHdc($hdc)
        $graphics.Dispose()
        if (-not [string]::IsNullOrWhiteSpace((Split-Path -Parent $Out))) { Ensure-QualityDirectory (Split-Path -Parent $Out) | Out-Null }
        $bitmap.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
        $bitmap.Dispose()
        Write-Output ("screenshot={0} printwindow={1} width={2} height={3}" -f $Out, $ok, $width, $height)
    } elseif ($Action -eq 'invoke') {
        if ([string]::IsNullOrWhiteSpace($Name)) { throw 'invoke requires -Name' }
        $target = Get-QualityElementByFragment -Root $root -Fragment $Name -RequireEnabled
        if ($null -eq $target) {
            $exited = try { $target = $null; $element = $null; foreach ($candidate in (Get-QualityElements $root)) { if ([string]$candidate.Current.Name -like "*$Name*") { $element = $candidate; break } }; $element } catch { $null }
            if ($null -eq $exited) { throw "No enabled element matched '$Name'" }
            $target = $exited
        }
        $invoked = $false
        try { $pattern = $target.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern); $pattern.Invoke(); $invoked = $true } catch { $invoked = $false }
        if (-not $invoked) { try { $pattern = $target.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern); $pattern.Select(); $invoked = $true } catch { $invoked = $false } }
        if (-not $invoked) { try { $pattern = $target.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern); $pattern.Toggle(); $invoked = $true } catch { $invoked = $false } }
        if (-not $invoked) { try { $pattern = $target.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern); $pattern.Expand(); $invoked = $true } catch { $invoked = $false } }
        if (-not $invoked) { throw "Element '$Name' has no invokable UIA pattern" }
        Write-Output ("invoked={0}" -f [string]$target.Current.Name)
    } elseif ($Action -eq 'focus') {
        if ([string]::IsNullOrWhiteSpace($Name)) { throw 'focus requires -Name' }
        $target = Get-QualityElementByFragment -Root $root -Fragment $Name
        if ($null -eq $target) { throw "Element '$Name' not found" }
        $target.SetFocus()
        Start-Sleep -Milliseconds 100
        Write-Output ("focused={0}" -f [string]$target.Current.Name)
    }
} catch {
    $exitCode = 1
    Write-Error $_.Exception.Message
} finally {
    if ($null -ne $process) {
        $clean = Close-QualityProcess -Process $process -GracefulMs 5000
        if (-not $clean -and $exitCode -eq 0) { $exitCode = 1; Write-Output 'process did not close gracefully' }
        if ($process.HasExited -and $process.ExitCode -ne 0) { $exitCode = $process.ExitCode }
        try { $process.Dispose() } catch { }
    }
}
exit $exitCode
