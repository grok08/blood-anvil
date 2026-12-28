[CmdletBinding()]
param(
    [switch]$SkipReleaseBuild
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Format-Arg([string]$value) {
    if ($null -eq $value) { return '""' }
    if ($value.Length -eq 0) { return '""' }
    if ($value -match '[\s"]') {
        return '"' + ($value -replace '"', '\"') + '"'
    }
    return $value
}

function Invoke-CleanProcess {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [Parameter(Mandatory = $true)][string[]]$ArgumentList,
        [Parameter(Mandatory = $true)][string]$WorkingDirectory,
        [hashtable]$ExtraEnv = @{}
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.Arguments = (($ArgumentList | ForEach-Object { Format-Arg $_ }) -join ' ')
    $psi.WorkingDirectory = $WorkingDirectory
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $true
    $psi.EnvironmentVariables.Clear()
    $keep = @(
        'SystemRoot', 'WINDIR', 'ComSpec', 'PATHEXT', 'OS', 'PROCESSOR_ARCHITECTURE',
        'NUMBER_OF_PROCESSORS', 'USERPROFILE', 'HOME', 'HOMEDRIVE', 'HOMEPATH',
        'APPDATA', 'LOCALAPPDATA', 'TEMP', 'TMP', 'PATH', 'ProgramFiles',
        'ProgramFiles(x86)', 'ProgramData', 'USERNAME', 'USERDOMAIN', 'BLOOD_DB'
    )
    foreach ($name in $keep) {
        $value = [Environment]::GetEnvironmentVariable($name)
        if ($null -ne $value) {
            $psi.EnvironmentVariables[$name] = $value
        }
    }
    foreach ($key in $ExtraEnv.Keys) {
        $psi.EnvironmentVariables[$key] = [string]$ExtraEnv[$key]
    }
    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $psi
    if (-not $process.Start()) {
        throw "Failed to start $FilePath"
    }
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    $process.StandardInput.Close()
    $process.WaitForExit()
    $stdout = $stdoutTask.Result
    $stderr = $stderrTask.Result
    if ($stdout.Length -gt 0) {
        Write-Host $stdout.TrimEnd()
    }
    if ($stderr.Length -gt 0) {
        [Console]::Error.WriteLine($stderr.TrimEnd())
    }
    if ($process.ExitCode -ne 0) {
        throw "$FilePath exited with code $($process.ExitCode)"
    }
    return [pscustomobject]@{
        ExitCode = $process.ExitCode
        Output = $stdout
        Error = $stderr
    }
}

function Write-Utf8NoBom([string]$Path, [string]$Text) {
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = [IO.Path]::GetFullPath((Join-Path $scriptDir '..\..\..\..'))
$targetRoot = Join-Path $repoRoot 'target\blood-check\release'
$packageRoot = Join-Path $targetRoot 'windows-package'
$stage = Join-Path $packageRoot 'stage'
$buildTmp = Join-Path $targetRoot 'tmp\windows-package-build'

if (-not (Test-Path -LiteralPath (Join-Path $repoRoot 'apps\desktop-blood\package.blood'))) {
    throw "Repository root was not found from $scriptDir"
}

function Get-NormalizedFullPath([string]$Path) {
    return [IO.Path]::GetFullPath($Path).TrimEnd([char[]]@('\', '/'))
}

function Assert-UnderRoot([string]$Path, [string]$Root) {
    $full = Get-NormalizedFullPath $Path
    $rootFull = Get-NormalizedFullPath $Root
    if (-not [string]::Equals($full, $rootFull, [StringComparison]::OrdinalIgnoreCase) -and -not $full.StartsWith($rootFull + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing path outside expected root ${rootFull}: $full"
    }
}

function Assert-NoReparseChain([string]$Path, [string]$StopAtRoot) {
    $full = Get-NormalizedFullPath $Path
    $stop = Get-NormalizedFullPath $StopAtRoot
    Assert-UnderRoot $full $stop
    $current = $full
    while ($true) {
        if (Test-Path -LiteralPath $current) {
            $attrs = [IO.File]::GetAttributes($current)
            if (($attrs -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                throw "Refusing path containing a reparse point: $current"
            }
        }
        if ([string]::Equals($current, $stop, [StringComparison]::OrdinalIgnoreCase)) { break }
        $parent = [IO.Path]::GetDirectoryName($current)
        if ([string]::IsNullOrEmpty($parent) -or [string]::Equals($parent, $current, [StringComparison]::OrdinalIgnoreCase)) { break }
        $current = $parent
    }
}

function Assert-TreeHasNoReparse([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $attrs = [IO.File]::GetAttributes($Path)
    if (($attrs -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw "Refusing recursive cleanup of reparse point: $Path"
    }
    if (($attrs -band [IO.FileAttributes]::Directory) -ne 0) {
        foreach ($entry in [IO.Directory]::GetFileSystemEntries($Path)) {
            Assert-TreeHasNoReparse $entry
        }
    }
}

function Remove-DisposableTree([string]$Path, [string]$Root, [string]$RelativeExpected) {
    $full = Get-NormalizedFullPath $Path
    $rootFull = Get-NormalizedFullPath $Root
    $expected = Get-NormalizedFullPath (Join-Path $rootFull $RelativeExpected)
    if (-not [string]::Equals($full, $expected, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing recursive cleanup of unexpected path $full (expected $expected)"
    }
    Assert-NoReparseChain $full $rootFull
    if (-not (Test-Path -LiteralPath $full)) { return }
    Assert-TreeHasNoReparse $full
    Remove-Item -LiteralPath $full -Recurse -Force
}

function Remove-SafeFile([string]$Path, [string]$Root) {
    $full = Get-NormalizedFullPath $Path
    Assert-UnderRoot $full $Root
    Assert-NoReparseChain $full $Root
    if (-not (Test-Path -LiteralPath $full)) { return }
    $attrs = [IO.File]::GetAttributes($full)
    if (($attrs -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw "Refusing to remove reparse point file: $full"
    }
    if (($attrs -band [IO.FileAttributes]::Directory) -ne 0) {
        throw "Refusing to remove a directory as a file: $full"
    }
    Remove-Item -LiteralPath $full -Force
}

$bun = (Get-Command bun -ErrorAction Stop).Source
$csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) {
    $csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
}
if (-not (Test-Path -LiteralPath $csc)) {
    throw 'MS .NET Framework 4 csc.exe was not found.'
}
$vite = Join-Path $repoRoot 'apps\web\node_modules\vite\bin\vite.js'
if (-not (Test-Path -LiteralPath $vite)) {
    throw "Vite entry was not found at $vite. Run bun install in the repository checkout first."
}
$bunExe = (Get-Item -LiteralPath $bun).FullName

# Read and cross-check application/server/web/Blood versions without changing manifests.
$rootPackage = Get-Content -LiteralPath (Join-Path $repoRoot 'package.json') -Raw | ConvertFrom-Json
$serverPackage = Get-Content -LiteralPath (Join-Path $repoRoot 'apps\server\package.json') -Raw | ConvertFrom-Json
$webPackage = Get-Content -LiteralPath (Join-Path $repoRoot 'apps\web\package.json') -Raw | ConvertFrom-Json
$bloodPackageText = Get-Content -LiteralPath (Join-Path $repoRoot 'apps\desktop-blood\package.blood') -Raw
if ($bloodPackageText -notmatch 'version:\s*"([^"]+)"') {
    throw 'apps/desktop-blood/package.blood version was not found.'
}
$version = [string]$rootPackage.version
if ([string]$serverPackage.version -ne $version -or [string]$webPackage.version -ne $version -or $Matches[1] -ne $version) {
    throw "Version mismatch: package.json=$version apps/server/package.json=$($serverPackage.version) apps/web/package.json=$($webPackage.version) package.blood=$($Matches[1])"
}

Assert-NoReparseChain $targetRoot $repoRoot
Assert-NoReparseChain $packageRoot $targetRoot
Assert-NoReparseChain $buildTmp $targetRoot
New-Item -ItemType Directory -Force -Path $packageRoot | Out-Null
New-Item -ItemType Directory -Force -Path $targetRoot | Out-Null
New-Item -ItemType Directory -Force -Path $targetRoot | Out-Null
Remove-DisposableTree -Path $stage -Root $packageRoot -RelativeExpected 'stage'
Remove-DisposableTree -Path $buildTmp -Root $targetRoot -RelativeExpected 'tmp\windows-package-build'
$oldOutputs = Get-ChildItem -LiteralPath $packageRoot -File -ErrorAction SilentlyContinue | Where-Object {
    $_.Name -match '^Blood-Anvil-(Setup|Payload)-.*\.(exe|zip)$' -or $_.Name -in @('build-info.json', 'build-identity.txt', 'SHA256SUMS.txt')
}
foreach ($oldOutput in $oldOutputs) {
    Remove-SafeFile -Path $oldOutput.FullName -Root $packageRoot
}
New-Item -ItemType Directory -Force -Path $stage | Out-Null
New-Item -ItemType Directory -Force -Path $buildTmp | Out-Null
Assert-NoReparseChain $stage $targetRoot
Assert-NoReparseChain $buildTmp $targetRoot

Write-Host "Blood Anvil $version packaging build"
Write-Host "Repository: $repoRoot"

# 1. Built web client (static assets, fonts and OFL license come from apps/web/public).
$webStage = Join-Path $stage 'server\web'
Invoke-CleanProcess -FilePath $bun -ArgumentList @($vite, 'build', '--outDir', $webStage, '--emptyOutDir', '--logLevel', 'warn') -WorkingDirectory (Join-Path $repoRoot 'apps\web') | Out-Null
if (-not (Test-Path -LiteralPath (Join-Path $webStage 'index.html'))) {
    throw 'Vite did not produce server/web/index.html'
}

# 2. Bundled server entry, local Pyodide worker and runtime assets.
$serverApp = Join-Path $stage 'server\app'
$serverRuntime = Join-Path $stage 'server\runtime'
New-Item -ItemType Directory -Force -Path $serverApp | Out-Null
New-Item -ItemType Directory -Force -Path $serverRuntime | Out-Null
Invoke-CleanProcess -FilePath $bun -ArgumentList @(
    'build', (Join-Path $repoRoot 'apps\server\src\index.ts'),
    '--target=bun', '--format=esm',
    '--outfile', (Join-Path $serverApp 'index.js')
) -WorkingDirectory $buildTmp | Out-Null
Invoke-CleanProcess -FilePath $bun -ArgumentList @(
    'build', (Join-Path $repoRoot 'packages\tools\src\sandbox\pyodide-worker.ts'),
    '--target=bun', '--format=esm',
    '--outfile', (Join-Path $serverApp 'pyodide-worker.ts')
) -WorkingDirectory $buildTmp | Out-Null

$pyodideDir = Join-Path $repoRoot 'packages\tools\node_modules\pyodide'
foreach ($asset in @('pyodide.asm.mjs', 'pyodide.asm.wasm', 'python_stdlib.zip', 'pyodide-lock.json')) {
    $sourceAsset = Join-Path $pyodideDir $asset
    if (-not (Test-Path -LiteralPath $sourceAsset)) {
        throw "Pyodide runtime asset is missing: $sourceAsset"
    }
    Copy-Item -LiteralPath $sourceAsset -Destination (Join-Path $serverApp $asset) -Force
}

$launcherTemplate = Join-Path $scriptDir 'launcher.js'
$launcherText = [IO.File]::ReadAllText($launcherTemplate, [Text.Encoding]::UTF8)
if (-not $launcherText.Contains('__BLOOD_ANVIL_VERSION__')) {
    throw 'launcher.js is missing its version placeholder.'
}
$launcherText = $launcherText.Replace('__BLOOD_ANVIL_VERSION__', $version)
Write-Utf8NoBom -Path (Join-Path $serverApp 'launcher.js') -Text $launcherText

$skillsSource = Join-Path $repoRoot 'packages\skills\skills'
$skillsDest = Join-Path $stage 'server\skills'
Copy-Item -LiteralPath $skillsSource -Destination $skillsDest -Recurse -Force
$skillCount = (Get-ChildItem -LiteralPath $skillsDest -Recurse -File -Filter 'SKILL.md').Count
if ($skillCount -eq 0) {
    throw 'Built-in skills were not staged.'
}

Copy-Item -LiteralPath $bunExe -Destination (Join-Path $serverRuntime 'bun.exe') -Force
if (-not (Test-Path -LiteralPath (Join-Path $serverRuntime 'bun.exe'))) {
    throw 'Bundled bun.exe was not staged.'
}

# 3. Native Blood desktop executable.
$desktopOut = Join-Path $stage 'blood-anvil.exe'
if (-not $SkipReleaseBuild) {
    $runScript = Join-Path $repoRoot 'scripts\blood\run.ps1'
    if (-not (Test-Path -LiteralPath $runScript)) {
        throw "Blood run script was not found at $runScript"
    }
    & $runScript build -o $desktopOut
    if ($LASTEXITCODE -ne 0) {
        throw "Blood build failed with exit code $LASTEXITCODE"
    }
} else {
    $baselineExe = Join-Path $repoRoot 'target\blood-check\anvil-blood.exe'
    if (-not (Test-Path -LiteralPath $baselineExe)) {
        throw "SkipReleaseBuild was set but the verified executable was not found at $baselineExe"
    }
    Copy-Item -LiteralPath $baselineExe -Destination $desktopOut -Force
}
if (-not (Test-Path -LiteralPath $desktopOut)) {
    throw "Blood executable was not produced at $desktopOut"
}

# 4. Licenses, notices and user instructions.
Copy-Item -LiteralPath (Join-Path $repoRoot 'LICENSE') -Destination (Join-Path $stage 'LICENSE') -Force
Copy-Item -LiteralPath (Join-Path $scriptDir 'README.txt') -Destination (Join-Path $stage 'README.txt') -Force
Copy-Item -LiteralPath (Join-Path $scriptDir 'THIRD_PARTY_NOTICES.txt') -Destination (Join-Path $stage 'THIRD_PARTY_NOTICES.txt') -Force
New-Item -ItemType Directory -Force -Path (Join-Path $stage 'licenses') | Out-Null
Copy-Item -LiteralPath (Join-Path $repoRoot 'apps\web\public\fonts\openmono-1.001\OFL.txt') -Destination (Join-Path $stage 'licenses\OpenMono-OFL.txt') -Force
# The desktop loads OpenMono from `fonts` next to its executable.
New-Item -ItemType Directory -Force -Path (Join-Path $stage 'fonts') | Out-Null
Copy-Item -Path (Join-Path $repoRoot 'apps\desktop-blood\fixtures\host\fonts\*.ttf') -Destination (Join-Path $stage 'fonts') -Force
$bloodToolRoot = Join-Path $repoRoot 'target\blood-check'
foreach ($pair in @(
    @('LICENSE', 'licenses\Blood-LICENSE.txt'),
    @('THIRD-PARTY-NOTICES.md', 'licenses\Blood-THIRD-PARTY-NOTICES.txt'),
    @('UNICODE-LICENSE.txt', 'licenses\Unicode-LICENSE.txt')
)) {
    $source = Join-Path $bloodToolRoot $pair[0]
    if (Test-Path -LiteralPath $source) {
        Copy-Item -LiteralPath $source -Destination (Join-Path $stage $pair[1]) -Force
    }
}
foreach ($requiredLicense in @('licenses\Blood-LICENSE.txt', 'licenses\Blood-THIRD-PARTY-NOTICES.txt')) {
    if (-not (Test-Path -LiteralPath (Join-Path $stage $requiredLicense))) {
        throw "Blood toolchain license file is missing: $requiredLicense"
    }
}

# 5. Compile the uninstaller into the payload.
$buildInfoPath = Join-Path $buildTmp 'BuildInfo.cs'
Write-Utf8NoBom -Path $buildInfoPath -Text ("namespace BloodAnvilPackaging {{ internal static class BuildInfo {{ public const string Version = `"{0}`"; }} }}" -f $version.Replace('"', '\"'))
$coreSource = Join-Path $scriptDir 'installer\InstallerCore.cs'
$installerSource = Join-Path $scriptDir 'installer\Installer.cs'
$uninstallerSource = Join-Path $scriptDir 'installer\Uninstaller.cs'
$appManifest = Join-Path $buildTmp 'asInvoker.manifest'
Write-Utf8NoBom -Path $appManifest -Text @'
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">
  <assemblyIdentity version="1.0.0.0" name="Blood.Anvil.Setup"/>
  <trustInfo xmlns="urn:schemas-microsoft-com:asm.v3">
    <security>
      <requestedPrivileges>
        <requestedExecutionLevel level="asInvoker" uiAccess="false"/>
      </requestedPrivileges>
    </security>
  </trustInfo>
</assembly>
'@
$icon = Join-Path $scriptDir 'blood-anvil.ico'
if (-not (Test-Path -LiteralPath $icon)) {
    throw "Installer icon was not found at $icon"
}
$uninstallerOut = Join-Path $stage 'Uninstall.exe'
Invoke-CleanProcess -FilePath $csc -ArgumentList @(
    '/nologo', '/optimize+', '/target:winexe', '/platform:anycpu',
    "/win32manifest:$appManifest", "/win32icon:$icon",
    "/out:$uninstallerOut",
    '/r:System.dll', '/r:System.Core.dll', '/r:System.Drawing.dll', '/r:System.Windows.Forms.dll',
    '/r:System.IO.Compression.dll', '/r:System.IO.Compression.FileSystem.dll',
    $coreSource, $uninstallerSource, $buildInfoPath
) -WorkingDirectory $buildTmp | Out-Null

# 6. Deterministic payload manifest (all files below the stage root).
$stageFull = [IO.Path]::GetFullPath($stage)
$manifestFiles = New-Object System.Collections.ArrayList
foreach ($file in (Get-ChildItem -LiteralPath $stage -Recurse -File | Sort-Object FullName)) {
    $relative = $file.FullName.Substring($stageFull.Length + 1).Replace('\', '/')
    if ($relative -eq 'manifest.json') { continue }
    $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    [void]$manifestFiles.Add([ordered]@{
        path = $relative
        bytes = [int64]$file.Length
        sha256 = $hash
    })
}
$stageFileCountBeforeManifest = (Get-ChildItem -LiteralPath $stage -Recurse -File).Count
$stageBytesBeforeManifest = (Get-ChildItem -LiteralPath $stage -Recurse -File | Measure-Object Length -Sum).Sum
$manifestObject = [ordered]@{
    schema = 1
    app = 'blood-anvil'
    version = $version
    product_id = 'com.bloodanvil.desktop'
    product_guid = '{6b1f4e2a-9d3c-4a57-8e21-c0b5a7d9f314}'
    installer_guid = '{c7a4e1d8-2f6b-4c93-a015-7d9e3b4f6c82}'
    uninstall_guid = '{a4d2c7e9-5b18-4f63-b0e8-1c9d3a6f7b20}'
    managed_port = 3101
    instance_lock = 'Local\BloodAnvil.Desktop.Instance'
    files = $manifestFiles
}
$manifestJson = $manifestObject | ConvertTo-Json -Depth 5
Write-Utf8NoBom -Path (Join-Path $stage 'manifest.json') -Text ($manifestJson + "`n")

# 7. Compile installer stub.
$setupStub = Join-Path $buildTmp 'SetupStub.exe'
Invoke-CleanProcess -FilePath $csc -ArgumentList @(
    '/nologo', '/optimize+', '/target:winexe', '/platform:anycpu',
    "/win32manifest:$appManifest", "/win32icon:$icon",
    "/out:$setupStub",
    '/r:System.dll', '/r:System.Core.dll', '/r:System.Drawing.dll', '/r:System.Windows.Forms.dll',
    '/r:System.IO.Compression.dll', '/r:System.IO.Compression.FileSystem.dll',
    $coreSource, $installerSource, $buildInfoPath
) -WorkingDirectory $buildTmp | Out-Null

# 8. Deterministic payload zip, installer exe (stub + payload + footer).
$payloadZip = Join-Path $packageRoot ("Blood-Anvil-Payload-{0}.zip" -f $version)
$installerPath = Join-Path $packageRoot ("Blood-Anvil-Setup-{0}.exe" -f $version)
Remove-SafeFile -Path $payloadZip -Root $packageRoot
Remove-SafeFile -Path $installerPath -Root $packageRoot

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zipFiles = Get-ChildItem -LiteralPath $stage -Recurse -File | Sort-Object { $_.FullName.Substring($stageFull.Length + 1).Replace('\', '/') }
$fixedTime = [DateTimeOffset]::new(2000, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
$archive = [System.IO.Compression.ZipFile]::Open($payloadZip, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($file in $zipFiles) {
        $relative = $file.FullName.Substring($stageFull.Length + 1).Replace('\', '/')
        $entry = $archive.CreateEntry($relative, [System.IO.Compression.CompressionLevel]::Optimal)
        $entry.LastWriteTime = $fixedTime
        $input = [IO.File]::OpenRead($file.FullName)
        try {
            $output = $entry.Open()
            try {
                $input.CopyTo($output)
            } finally {
                $output.Dispose()
            }
        } finally {
            $input.Dispose()
        }
    }
} finally {
    $archive.Dispose()
}

$payloadHash = (Get-FileHash -LiteralPath $payloadZip -Algorithm SHA256).Hash.ToLowerInvariant()
$payloadHashBytes = New-Object byte[] 32
for ($i = 0; $i -lt 32; $i++) {
    $payloadHashBytes[$i] = [Convert]::ToByte($payloadHash.Substring($i * 2, 2), 16)
}
Copy-Item -LiteralPath $setupStub -Destination $installerPath -Force
$stubLength = (Get-Item -LiteralPath $setupStub).Length
$payloadLength = (Get-Item -LiteralPath $payloadZip).Length
$installerStream = [IO.File]::Open($installerPath, [IO.FileMode]::Open, [IO.FileAccess]::Write, [IO.FileShare]::None)
try {
    $installerStream.Seek(0, [IO.SeekOrigin]::End) | Out-Null
    $payloadStream = [IO.File]::OpenRead($payloadZip)
    try {
        $payloadStream.CopyTo($installerStream)
    } finally {
        $payloadStream.Dispose()
    }
    $magicBytes = [Text.Encoding]::ASCII.GetBytes('BLOODPKG')
    $installerStream.Write($magicBytes, 0, $magicBytes.Length)
    $offsetBytes = [BitConverter]::GetBytes([Int64]$stubLength)
    $installerStream.Write($offsetBytes, 0, 8)
    $lengthBytes = [BitConverter]::GetBytes([Int64]$payloadLength)
    $installerStream.Write($lengthBytes, 0, 8)
    $installerStream.Write($payloadHashBytes, 0, 32)
} finally {
    $installerStream.Dispose()
}
$installerLength = (Get-Item -LiteralPath $installerPath).Length
if ($installerLength -ne ($stubLength + $payloadLength + 56)) {
    throw 'Installer payload footer layout verification failed.'
}
$installerHash = (Get-FileHash -LiteralPath $installerPath -Algorithm SHA256).Hash.ToLowerInvariant()
$bunVersionResult = Invoke-CleanProcess -FilePath $bun -ArgumentList @('--version') -WorkingDirectory $buildTmp
$bunVersion = $bunVersionResult.Output.Trim()
$desktopHash = (Get-FileHash -LiteralPath (Join-Path $stage 'blood-anvil.exe') -Algorithm SHA256).Hash.ToLowerInvariant()
$desktopBytes = (Get-Item -LiteralPath (Join-Path $stage 'blood-anvil.exe')).Length
$manifestPath = Join-Path $stage 'manifest.json'
$manifestHash = (Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
$manifestBytes = (Get-Item -LiteralPath $manifestPath).Length

$summary = [ordered]@{
    schema = 1
    app = 'blood-anvil'
    version = $version
    build_profile = 'blood-release'
    bun_version = $bunVersion
    payload_zip = [ordered]@{
        path = ('windows-package/' + (Split-Path -Leaf $payloadZip))
        bytes = [int64]$payloadLength
        sha256 = $payloadHash
    }
    installer = [ordered]@{
        path = ('windows-package/' + (Split-Path -Leaf $installerPath))
        bytes = [int64]$installerLength
        sha256 = $installerHash
    }
    stage = [ordered]@{
        path = 'windows-package/stage'
        files = [int64](Get-ChildItem -LiteralPath $stage -Recurse -File).Count
        bytes = [int64]((Get-ChildItem -LiteralPath $stage -Recurse -File | Measure-Object Length -Sum).Sum)
    }
    payload_manifest_files = [int64]$stageFileCountBeforeManifest
    payload_manifest_bytes = [int64]$stageBytesBeforeManifest
    bundled_skills = [int64]$skillCount
}
$summaryJson = $summary | ConvertTo-Json -Depth 6
Write-Utf8NoBom -Path (Join-Path $packageRoot 'build-info.json') -Text ($summaryJson + "`n")

$identityLines = @(
    'app=blood-anvil',
    "version=$version",
    'build_profile=blood-release',
    "bun_version=$bunVersion",
    'product_id=com.bloodanvil.desktop',
    'product_guid={6b1f4e2a-9d3c-4a57-8e21-c0b5a7d9f314}',
    'installer_guid={c7a4e1d8-2f6b-4c93-a015-7d9e3b4f6c82}',
    'uninstall_guid={a4d2c7e9-5b18-4f63-b0e8-1c9d3a6f7b20}',
    'managed_port=3101',
    'instance_lock=Local\BloodAnvil.Desktop.Instance',
    "installer=$((Split-Path -Leaf $installerPath))",
    "installer_bytes=$installerLength",
    "installer_sha256=$installerHash",
    "payload=$((Split-Path -Leaf $payloadZip))",
    "payload_bytes=$payloadLength",
    "payload_sha256=$payloadHash",
    "blood_exe_bytes=$desktopBytes",
    "blood_exe_sha256=$desktopHash",
    "manifest_bytes=$manifestBytes",
    "manifest_sha256=$manifestHash",
    "payload_files=$stageFileCountBeforeManifest",
    "stage_files=$((Get-ChildItem -LiteralPath $stage -Recurse -File).Count)",
    "bundled_skills=$skillCount"
)
Write-Utf8NoBom -Path (Join-Path $packageRoot 'build-identity.txt') -Text (($identityLines -join "`n") + "`n")

$sums = New-Object System.Collections.ArrayList
$keyFiles = @(
    $installerPath,
    $payloadZip,
    (Join-Path $stage 'blood-anvil.exe'),
    (Join-Path $stage 'server\runtime\bun.exe'),
    (Join-Path $stage 'server\app\index.js'),
    (Join-Path $stage 'server\app\launcher.js'),
    (Join-Path $stage 'server\app\pyodide-worker.ts'),
    (Join-Path $stage 'server\web\index.html'),
    (Join-Path $stage 'Uninstall.exe'),
    (Join-Path $stage 'manifest.json')
)
foreach ($keyFile in $keyFiles) {
    if (Test-Path -LiteralPath $keyFile) {
        $hash = (Get-FileHash -LiteralPath $keyFile -Algorithm SHA256).Hash.ToLowerInvariant()
        $relative = $keyFile.Substring($packageRoot.Length + 1).Replace('\', '/')
        [void]$sums.Add(("{0}  {1}" -f $hash, $relative))
    }
}
Write-Utf8NoBom -Path (Join-Path $packageRoot 'SHA256SUMS.txt') -Text (($sums -join "`n") + "`n")

Write-Host ("Built installer: {0} ({1:N0} bytes, sha256 {2})" -f $installerPath, $installerLength, $installerHash)
Write-Host ("Payload zip:    {0} ({1:N0} bytes, sha256 {2})" -f $payloadZip, $payloadLength, $payloadHash)
Write-Host ("Stage:          {0} files, {1:N0} bytes" -f $summary.stage.files, $summary.stage.bytes)
