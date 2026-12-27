# Shared read-only helper functions for the quality lane harness scripts.
# The scripts read fixtures from apps/desktop-blood/fixtures/quality and write
# only to ignored target/blood-check/runs/<run>/quality or explicit output paths.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)

function Get-QualityRepoRoot {
    return (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..\..')).Path
}

function Get-QualityFixtureRoot {
    return (Join-Path (Get-QualityRepoRoot) 'apps\desktop-blood\fixtures\quality')
}

function Get-QualityReportRoot {
    return (Join-Path (Get-QualityRepoRoot) 'apps\desktop-blood\reports\quality')
}

function Get-QualityDefaultOutputRoot {
    $run = $env:BLOOD_QUALITY_RUN
    if ([string]::IsNullOrWhiteSpace($run)) { $run = 'quality-local' }
    return (Join-Path (Get-QualityRepoRoot) "target\blood-check\runs\$run\quality")
}

function Ensure-QualityDirectory {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Force -Path $Path | Out-Null
    }
    return (Resolve-Path -LiteralPath $Path).Path
}

function Write-QualityUtf8 {
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][string]$Text)
    $parent = Split-Path -Parent $Path
    if (-not [string]::IsNullOrEmpty($parent)) { Ensure-QualityDirectory $parent | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

function Write-QualityJson {
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)]$Object)
    $json = $Object | ConvertTo-Json -Depth 10
    Write-QualityUtf8 -Path $Path -Text ($json + [Environment]::NewLine)
}

function Get-QualitySha256 {
    param([Parameter(Mandatory = $true)][string]$Path)
    return (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash.ToLowerInvariant()
}

function Get-QualityStats {
    param([double[]]$Samples = @())
    if ($null -eq $Samples -or $Samples.Count -eq 0) {
        return [ordered]@{ count = 0; min = 0.0; max = 0.0; mean = 0.0; p50 = 0.0; p95 = 0.0 }
    }
    $ordered = @($Samples | Sort-Object)
    $count = $ordered.Count
    $sum = 0.0
    foreach ($v in $ordered) { $sum += [double]$v }
    $mid = [int][Math]::Floor($count / 2)
    $p50 = if ($count % 2 -eq 0) { ([double]$ordered[$mid - 1] + [double]$ordered[$mid]) / 2.0 } else { [double]$ordered[$mid] }
    $rank = [int][Math]::Ceiling(0.95 * $count)
    if ($rank -lt 1) { $rank = 1 }
    if ($rank -gt $count) { $rank = $count }
    return [ordered]@{
        count = $count
        min = [double]$ordered[0]
        max = [double]$ordered[$count - 1]
        mean = $sum / $count
        p50 = $p50
        p95 = [double]$ordered[$rank - 1]
    }
}

# Parse a pipe-delimited fixture with optional "# key=value" metadata lines.
# Returns @{ metadata = @{}; rows = @( @{ line = <int>; fields = @(...) } ) }
function Read-QualityPipeFixture {
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][int]$ExpectedFields)
    $metadata = @{}
    $rows = New-Object System.Collections.Generic.List[object]
    $lineNumber = 0
    foreach ($raw in [System.IO.File]::ReadAllLines($Path)) {
        $lineNumber++
        $line = $raw.Trim()
        if ($line.Length -eq 0) { continue }
        if ($line.StartsWith('#')) {
            $body = $line.Substring(1).Trim()
            $eq = $body.IndexOf('=')
            if ($eq -gt 0) {
                $metadata[$body.Substring(0, $eq).Trim()] = $body.Substring($eq + 1).Trim()
            }
            continue
        }
        $fields = @($line.Split('|') | ForEach-Object { $_.Trim() })
        if ($fields.Count -ne $ExpectedFields) {
            throw "$Path`:$lineNumber expected $ExpectedFields pipe fields, got $($fields.Count)"
        }
        $rows.Add(@{ line = $lineNumber; fields = $fields })
    }
    return @{ metadata = $metadata; rows = $rows.ToArray() }
}

function Get-QualityEnvironment {
    $os = [System.Environment]::OSVersion.VersionString
    $cpu = ''
    $gpu = ''
    $dpi = ''
    try {
        $dpi = [string][BloodQualityWin32]::GetDpiForSystem()
    } catch {
        try {
            $dpi = [string](Get-ItemProperty 'HKCU:\Control Panel\Desktop\WindowMetrics' -ErrorAction Stop).AppliedDPI
        } catch { $dpi = '' }
    }
    try {
        $cpuName = (Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1 -ExpandProperty Name)
        if ($null -ne $cpuName) { $cpu = [string]$cpuName }
        $gpuNames = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name)
        if ($gpuNames.Count -gt 0) { $gpu = ($gpuNames -join '; ') }
    } catch {
        # Environment inventory is best-effort and recorded as empty when unavailable.
    }
    return [ordered]@{
        os = $os
        cpu = $cpu
        gpu = $gpu
        dpi = $dpi
        compiler = 'Blood 0.0.25 (pinned package.lock)'
        powershell = $PSVersionTable.PSVersion.ToString()
        generatedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
}

if (-not ('BloodQualityWin32' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class BloodQualityWin32 {
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc callback, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr hWnd, StringBuilder text, int maxCount);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdc, uint flags);
    [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr hWnd, int command);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern uint GetDpiForSystem();
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
    public static IntPtr FindVisibleWindow(int processId) {
        IntPtr found = IntPtr.Zero;
        IntPtr hidden = IntPtr.Zero;
        EnumWindows(delegate(IntPtr hWnd, IntPtr lParam) {
            uint owner = 0;
            GetWindowThreadProcessId(hWnd, out owner);
            if (owner == (uint)processId) {
                RECT r;
                if (GetWindowRect(hWnd, out r) && (r.Right - r.Left) > 0 && (r.Bottom - r.Top) > 0) {
                    if (IsWindowVisible(hWnd)) {
                        found = hWnd;
                        return false;
                    }
                    if (hidden == IntPtr.Zero) { hidden = hWnd; }
                }
            }
            return true;
        }, IntPtr.Zero);
        return found != IntPtr.Zero ? found : hidden;
    }
    public static string WindowTitle(IntPtr hWnd) {
        StringBuilder builder = new StringBuilder(512);
        GetWindowTextW(hWnd, builder, 512);
        return builder.ToString();
    }
}
'@
}

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

function Wait-QualityProcessWindow {
    param(
        [Parameter(Mandatory = $true)][System.Diagnostics.Process]$Process,
        [int]$TimeoutMs = 15000,
        [ScriptBlock]$OnPoll = $null
    )
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $handle = [IntPtr]::Zero
    while ($watch.ElapsedMilliseconds -lt $TimeoutMs) {
        $Process.Refresh()
        if ($Process.HasExited) { break }
        $handle = [BloodQualityWin32]::FindVisibleWindow($Process.Id)
        if ($null -ne $OnPoll) { & $OnPoll $watch.Elapsed.TotalMilliseconds $handle }
        if ($handle -ne [IntPtr]::Zero) { return @{ handle = $handle; ms = $watch.Elapsed.TotalMilliseconds } }
        Start-Sleep -Milliseconds 20
    }
    return @{ handle = [IntPtr]::Zero; ms = $watch.Elapsed.TotalMilliseconds }
}

function Get-QualityRootElement {
    param([Parameter(Mandatory = $true)][IntPtr]$Handle, [int]$TimeoutMs = 5000)
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    while ($watch.ElapsedMilliseconds -lt $TimeoutMs) {
        try {
            $root = [System.Windows.Automation.AutomationElement]::FromHandle($Handle)
            if ($null -ne $root) { return $root }
        } catch {
            # Provider may still be starting.
        }
        Start-Sleep -Milliseconds 50
    }
    return $null
}

function Get-QualityElements {
    param([Parameter(Mandatory = $true)]$Root)
    return $Root.FindAll(
        [System.Windows.Automation.TreeScope]::Descendants,
        [System.Windows.Automation.Condition]::TrueCondition
    )
}

function Get-QualityElementName {
    param($Element)
    try {
        $name = $Element.Current.Name
        if ($null -eq $name) { return '' }
        return [string]$name
    } catch {
        return ''
    }
}

function Get-QualityElementRect {
    param($Element)
    try {
        return $Element.Current.BoundingRectangle
    } catch {
        return [System.Windows.Rect]::Empty
    }
}

function Get-QualityElementByFragment {
    param([Parameter(Mandatory = $true)]$Root, [Parameter(Mandatory = $true)][string]$Fragment, [switch]$RequireEnabled)
    $elements = Get-QualityElements $Root
    $fallback = $null
    foreach ($element in $elements) {
        try {
            $name = Get-QualityElementName $element
            if (-not $name.Contains($Fragment)) { continue }
            if ($RequireEnabled -and -not $element.Current.IsEnabled) { continue }
            if ($name.Trim() -eq $Fragment.Trim()) { return $element }
            if ($null -eq $fallback) { $fallback = $element }
        } catch {
            # Transient provider node.
        }
    }
    return $fallback
}

function Close-QualityProcess {
    param([Parameter(Mandatory = $true)][System.Diagnostics.Process]$Process, [int]$GracefulMs = 5000)
    if ($Process.HasExited) { return $true }
    try {
        if ($Process.CloseMainWindow()) {
            if ($Process.WaitForExit($GracefulMs)) { return $true }
        }
    } catch {
        # Fall through to explicit WM_CLOSE and cleanup.
    }
    $handle = [BloodQualityWin32]::FindVisibleWindow($Process.Id)
    if ($handle -ne [IntPtr]::Zero) {
        [void][BloodQualityWin32]::PostMessage($handle, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
        if ($Process.WaitForExit($GracefulMs)) { return $true }
    }
    if (-not $Process.HasExited) {
        try { $Process.Kill() } catch { }
        try { [void]$Process.WaitForExit(3000) } catch { }
    }
    return $false
}

function Format-QualityArguments {
    param([string[]]$ArgumentList = @())
    $parts = @()
    foreach ($arg in $ArgumentList) {
        $text = [string]$arg
        if ($text.Length -eq 0) {
            $parts += '""'
        } elseif ($text -match '[\s"]') {
            $parts += ('"' + ($text -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"')
        } else {
            $parts += $text
        }
    }
    return ($parts -join ' ')
}

function Invoke-QualityProcessCheck {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string[]]$ArgumentList = @(),
        [string]$WorkingDirectory = '',
        [int]$TimeoutMs = 120000
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.Arguments = Format-QualityArguments $ArgumentList
    if (-not [string]::IsNullOrWhiteSpace($WorkingDirectory)) { $psi.WorkingDirectory = $WorkingDirectory }
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $process = [System.Diagnostics.Process]::Start($psi)
    $outTask = $process.StandardOutput.ReadToEndAsync()
    $errTask = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit($TimeoutMs)) {
        try { $process.Kill() } catch { }
        throw "Process timed out after $TimeoutMs ms: $FilePath $($psi.Arguments)"
    }
    return [ordered]@{
        exitCode = $process.ExitCode
        stdout = $outTask.Result
        stderr = $errTask.Result
        file = $FilePath
        arguments = $ArgumentList
    }
}
