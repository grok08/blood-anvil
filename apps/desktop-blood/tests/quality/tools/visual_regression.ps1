# Visual and semantic-tree regression harness (tasks 11.01/11.02).
# Reads fixtures/quality/visual_matrix.txt, captures PNG + semantic tree for
# every scene/theme/scale/size case, hashes each capture and compares against
# the checked-in baseline directory when present.
param(
    [string]$Exe = '',
    [string]$Fixture = '',
    [string]$OutputDir = '',
    [string]$BaselineDir = '',
    [switch]$UpdateBaseline,
    [int]$ChannelTolerance = 0,
    [double]$MaxChangedRatio = 0.0,
    [int]$CaseTimeoutMs = 60000,
    [string[]]$ExtraArgs = @(),
    [switch]$AllowMissing
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'quality_common.ps1')

Add-Type -AssemblyName System.Drawing
if (-not ('BloodQualityImage' -as [type])) {
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public class BloodQualityImageResult {
    public bool Ok;
    public string Error = "";
    public int Width;
    public int Height;
    public long TotalPixels;
    public long ChangedPixels;
    public int MaxChannelDelta;
    public double MeanAbsDelta;
    public double ChangedRatio;
    public bool HasBounds;
    public int MinX;
    public int MinY;
    public int MaxX;
    public int MaxY;
    public bool Passed;
}
public static class BloodQualityImage {
    private static byte[] ReadBgra(string path, out int width, out int height) {
        using (Bitmap source = new Bitmap(path)) {
            width = source.Width;
            height = source.Height;
            using (Bitmap bitmap = source.Clone(new Rectangle(0, 0, width, height), PixelFormat.Format32bppArgb)) {
                BitmapData data = bitmap.LockBits(new Rectangle(0, 0, width, height), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                try {
                    byte[] bytes = new byte[Math.Abs(data.Stride) * height];
                    Marshal.Copy(data.Scan0, bytes, 0, bytes.Length);
                    return bytes;
                } finally {
                    bitmap.UnlockBits(data);
                }
            }
        }
    }
    public static string Dimensions(string path) {
        using (Bitmap bitmap = new Bitmap(path)) {
            return bitmap.Width + "x" + bitmap.Height;
        }
    }
    public static BloodQualityImageResult Compare(string baselinePath, string currentPath, int tolerance, double maxRatio) {
        BloodQualityImageResult result = new BloodQualityImageResult();
        try {
            int bw, bh, cw, ch;
            byte[] a = ReadBgra(baselinePath, out bw, out bh);
            byte[] b = ReadBgra(currentPath, out cw, out ch);
            result.Width = cw;
            result.Height = ch;
            if (bw != cw || bh != ch) {
                result.Error = "dimension mismatch: baseline " + bw + "x" + bh + " vs current " + cw + "x" + ch;
                result.Ok = true;
                result.Passed = false;
                return result;
            }
            int stride = cw * 4;
            long total = (long)cw * ch;
            long changed = 0;
            int maxDelta = 0;
            long sumAbs = 0;
            int minX = cw, minY = ch, maxX = 0, maxY = 0;
            bool hasBounds = false;
            for (int y = 0; y < ch; y++) {
                int row = y * stride;
                for (int x = 0; x < cw; x++) {
                    int offset = row + x * 4;
                    int pixelDelta = 0;
                    bool pixelChanged = false;
                    for (int c = 0; c < 4; c++) {
                        int delta = Math.Abs((int)a[offset + c] - (int)b[offset + c]);
                        sumAbs += delta;
                        if (delta > pixelDelta) pixelDelta = delta;
                        if (delta > tolerance) pixelChanged = true;
                    }
                    if (pixelDelta > maxDelta) maxDelta = pixelDelta;
                    if (pixelChanged) {
                        changed++;
                        if (x < minX) minX = x;
                        if (y < minY) minY = y;
                        if (x > maxX) maxX = x;
                        if (y > maxY) maxY = y;
                        hasBounds = true;
                    }
                }
            }
            result.Ok = true;
            result.TotalPixels = total;
            result.ChangedPixels = changed;
            result.MaxChannelDelta = maxDelta;
            result.MeanAbsDelta = (double)sumAbs / (double)(total * 4);
            result.ChangedRatio = (double)changed / (double)total;
            result.HasBounds = hasBounds;
            result.MinX = hasBounds ? minX : 0;
            result.MinY = hasBounds ? minY : 0;
            result.MaxX = hasBounds ? maxX : 0;
            result.MaxY = hasBounds ? maxY : 0;
            result.Passed = result.ChangedRatio <= maxRatio;
        } catch (Exception error) {
            result.Ok = false;
            result.Error = error.Message;
            result.Passed = false;
        }
        return result;
    }
    public static void SaveDiff(string baselinePath, string currentPath, string outPath, int tolerance) {
        int bw, bh, cw, ch;
        byte[] a = ReadBgra(baselinePath, out bw, out bh);
        byte[] b = ReadBgra(currentPath, out cw, out ch);
        if (bw != cw || bh != ch) return;
        int stride = cw * 4;
        byte[] output = new byte[stride * ch];
        for (int y = 0; y < ch; y++) {
            int row = y * stride;
            for (int x = 0; x < cw; x++) {
                int offset = row + x * 4;
                int maxDelta = 0;
                for (int c = 0; c < 4; c++) {
                    int delta = Math.Abs((int)a[offset + c] - (int)b[offset + c]);
                    if (delta > maxDelta) maxDelta = delta;
                }
                if (maxDelta > tolerance) {
                    output[offset + 0] = 40;
                    output[offset + 1] = 40;
                    output[offset + 2] = 240;
                    output[offset + 3] = 255;
                } else {
                    byte gray = (byte)(((int)b[offset + 0] + b[offset + 1] + b[offset + 2]) / 3);
                    output[offset + 0] = gray;
                    output[offset + 1] = gray;
                    output[offset + 2] = gray;
                    output[offset + 3] = 255;
                }
            }
        }
        using (Bitmap bitmap = new Bitmap(cw, ch, PixelFormat.Format32bppArgb)) {
            BitmapData data = bitmap.LockBits(new Rectangle(0, 0, cw, ch), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
            try { Marshal.Copy(output, 0, data.Scan0, output.Length); } finally { bitmap.UnlockBits(data); }
            bitmap.Save(outPath, ImageFormat.Png);
        }
    }
}
'@
}

if ([string]::IsNullOrWhiteSpace($Exe)) { $Exe = Join-Path (Get-QualityRepoRoot) 'target\blood-check\anvil-blood.exe' }
if ([string]::IsNullOrWhiteSpace($Fixture)) { $Fixture = Join-Path (Get-QualityFixtureRoot) 'visual_matrix.txt' }
if ([string]::IsNullOrWhiteSpace($OutputDir)) { $OutputDir = Join-Path (Get-QualityDefaultOutputRoot) 'visual' }
if ([string]::IsNullOrWhiteSpace($BaselineDir)) { $BaselineDir = Join-Path (Get-QualityReportRoot) 'baselines\visual' }
$OutputDir = Ensure-QualityDirectory $OutputDir
if ($UpdateBaseline) { $BaselineDir = Ensure-QualityDirectory $BaselineDir }
$snapshotDir = Ensure-QualityDirectory (Join-Path $OutputDir 'captures')
$treeDir = Ensure-QualityDirectory (Join-Path $OutputDir 'trees')
$diffDir = Ensure-QualityDirectory (Join-Path $OutputDir 'diffs')

if (-not (Test-Path -LiteralPath $Exe)) {
    if ($AllowMissing) {
        Write-Output "BLOCKED: executable not found at $Exe"
        exit 2
    }
    throw "Executable not found: $Exe"
}
$Exe = (Resolve-Path -LiteralPath $Exe).Path
$repoRoot = Get-QualityRepoRoot
$fixtureData = Read-QualityPipeFixture -Path $Fixture -ExpectedFields 7
$baselineId = $fixtureData.metadata['baseline_id']
$matrixVersion = $fixtureData.metadata['version']
if ([string]::IsNullOrWhiteSpace($baselineId)) { throw "Visual fixture is missing baseline_id metadata" }

$results = New-Object System.Collections.Generic.List[object]
$anyFailure = $false
$anyBlocked = $false
$anyCapture = $false

foreach ($row in $fixtureData.rows) {
    $f = $row.fields
    $caseId = $f[0]
    $scene = $f[1]
    $theme = $f[2]
    $scale = [int]$f[3]
    $width = [int]$f[4]
    $height = [int]$f[5]
    $flags = $f[6]
    $snapPath = Join-Path $snapshotDir ($caseId + '.png')
    $treePath = Join-Path $treeDir ($caseId + '.tree.json')
    if (Test-Path -LiteralPath $snapPath) { Remove-Item -LiteralPath $snapPath -Force }
    if (Test-Path -LiteralPath $treePath) { Remove-Item -LiteralPath $treePath -Force }
    $arguments = @('--scene', $scene, '--theme', $theme, '--size', ("{0}x{1}" -f $width, $height), '--scale', [string]$scale, '--at', '0', '--snap', $snapPath, '--tree', $treePath)
    if ($flags.Contains('settle')) { $arguments += '--settle' }
    $arguments += $ExtraArgs
    $run = Invoke-QualityProcessCheck -FilePath $Exe -ArgumentList $arguments -WorkingDirectory $repoRoot -TimeoutMs $CaseTimeoutMs
    $captureOk = ($run.exitCode -eq 0) -and (Test-Path -LiteralPath $snapPath) -and ((Get-Item -LiteralPath $snapPath).Length -gt 0) -and (Test-Path -LiteralPath $treePath) -and ((Get-Item -LiteralPath $treePath).Length -gt 0)
    $record = [ordered]@{
        id = $caseId
        scene = $scene
        theme = $theme
        scale = $scale
        width = $width
        height = $height
        flags = $flags
        captureExitCode = $run.exitCode
        captureStderr = $run.stderr.Trim()
        snapPath = $snapPath
        treePath = $treePath
        snapSha256 = ''
        treeSha256 = ''
        status = 'fail'
        failure = ''
        pixelChanged = 0
        pixelTotal = 0
        pixelChangedRatio = 0.0
        pixelMaxDelta = 0
        treeMatch = $false
    }
    if (-not $captureOk) {
        $record.failure = "capture failed: exit=$($run.exitCode) snap=$(Test-Path -LiteralPath $snapPath) tree=$(Test-Path -LiteralPath $treePath) stderr=$($run.stderr.Trim())"
        $anyFailure = $true
        $results.Add([pscustomobject]$record)
        Write-Output ("VISUAL {0} FAIL {1}" -f $caseId, $record.failure)
        continue
    }
    $anyCapture = $true
    $record.snapSha256 = Get-QualitySha256 $snapPath
    $record.treeSha256 = Get-QualitySha256 $treePath

    if ($UpdateBaseline) {
        Copy-Item -LiteralPath $snapPath -Destination (Join-Path $BaselineDir ($caseId + '.png')) -Force
        Copy-Item -LiteralPath $treePath -Destination (Join-Path $BaselineDir ($caseId + '.tree.json')) -Force
        $record.status = 'pass'
        $record.failure = 'baseline updated'
        $results.Add([pscustomobject]$record)
        Write-Output ("VISUAL {0} baseline-updated" -f $caseId)
        continue
    }

    $baselineSnap = Join-Path $BaselineDir ($caseId + '.png')
    $baselineTree = Join-Path $BaselineDir ($caseId + '.tree.json')
    if (-not (Test-Path -LiteralPath $baselineSnap) -or -not (Test-Path -LiteralPath $baselineTree)) {
        $record.status = 'blocked'
        $record.failure = "missing baseline capture/tree for $caseId in $BaselineDir"
        $anyBlocked = $true
        $results.Add([pscustomobject]$record)
        Write-Output ("VISUAL {0} BLOCKED {1}" -f $caseId, $record.failure)
        continue
    }

    $diff = [BloodQualityImage]::Compare($baselineSnap, $snapPath, $ChannelTolerance, $MaxChangedRatio)
    if (-not $diff.Ok) {
        $record.status = 'fail'
        $record.failure = "image compare error: $($diff.Error)"
        $anyFailure = $true
        $results.Add([pscustomobject]$record)
        Write-Output ("VISUAL {0} FAIL {1}" -f $caseId, $record.failure)
        continue
    }
    $record.pixelChanged = $diff.ChangedPixels
    $record.pixelTotal = $diff.TotalPixels
    $record.pixelChangedRatio = $diff.ChangedRatio
    $record.pixelMaxDelta = $diff.MaxChannelDelta
    $baseTree = [System.IO.File]::ReadAllText($baselineTree).Replace("`r`n", "`n")
    $currentTree = [System.IO.File]::ReadAllText($treePath).Replace("`r`n", "`n")
    $treeMatch = ($baseTree -eq $currentTree)
    $record.treeMatch = $treeMatch
    $pixelPass = [bool]$diff.Passed
    $treePass = $treeMatch
    if (-not $pixelPass -and $diff.Error -eq '') {
        try {
            $diffPath = Join-Path $diffDir ($caseId + '.diff.png')
            [BloodQualityImage]::SaveDiff($baselineSnap, $snapPath, $diffPath, $ChannelTolerance)
            $record['diffPath'] = $diffPath
        } catch {
            $record['diffPath'] = ''
        }
    }
    if ($pixelPass -and $treePass) {
        $record.status = 'pass'
        $record.failure = ''
    } else {
        $record.status = 'fail'
        $messages = @()
        if (-not $pixelPass) {
            if ($diff.Error -ne '') { $messages += $diff.Error } else { $messages += ("image changed {0}/{1} ratio={2:N6} maxDelta={3}" -f $diff.ChangedPixels, $diff.TotalPixels, $diff.ChangedRatio, $diff.MaxChannelDelta) }
        }
        if (-not $treePass) { $messages += 'semantic tree differs from baseline' }
        $record.failure = ($messages -join '; ')
        $anyFailure = $true
    }
    $results.Add([pscustomobject]$record)
    Write-Output ("VISUAL {0} {1} changed={2}/{3} tree={4}" -f $caseId, $record.status.ToUpperInvariant(), $diff.ChangedPixels, $diff.TotalPixels, $treeMatch)
}

$manifest = [ordered]@{
    kind = 'visual-regression'
    baselineId = $baselineId
    matrixVersion = $matrixVersion
    fixture = $Fixture
    executable = $Exe
    executableSha256 = (Get-QualitySha256 $Exe)
    environment = Get-QualityEnvironment
    channelTolerance = $ChannelTolerance
    maxChangedRatio = $MaxChangedRatio
    baselineUpdated = [bool]$UpdateBaseline
    captureCount = $results.Count
    passed = ((-not $anyFailure) -and (-not $anyBlocked))
    blocked = $anyBlocked
    cases = $results.ToArray()
}
$manifestPath = Join-Path $OutputDir 'visual_manifest.json'
Write-QualityJson -Path $manifestPath -Object $manifest
Write-Output "VISUAL manifest written to $manifestPath"
if ($anyFailure) { exit 1 }
if ($anyBlocked) { exit 2 }
exit 0
