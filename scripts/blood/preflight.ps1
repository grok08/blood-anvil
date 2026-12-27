# Read-only check for the designated local fork. This is not an OS sandbox.
$ErrorActionPreference = 'Stop'
$expected = 'C:\Users\Umesh Chandra\pet-peeves\blood-anvil'
function Assert-BloodRoot([string]$path, [string]$target) {
    if ([IO.Path]::GetFullPath($path).TrimEnd('\') -ne $target) { throw "Unexpected path $path" }
}
Assert-BloodRoot $PWD.Path $expected
Assert-BloodRoot $PSScriptRoot "$expected\scripts\blood"
foreach ($name in 'GIT_DIR','GIT_COMMON_DIR','GIT_WORK_TREE','GIT_INDEX_FILE','GIT_OBJECT_DIRECTORY','GIT_ALTERNATE_OBJECT_DIRECTORIES') {
    if (Test-Path "Env:$name") { throw "Remove Git override $name from this process before working" }
}
foreach ($path in '.', '.git', '.git/objects', 'apps', 'apps/desktop-blood', 'docs', 'docs/blood', 'scripts', 'scripts/blood', 'target','target/blood-check') {
    if ((Test-Path -LiteralPath $path) -and ((Get-Item -Force -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Redirected path $path" }
}
if (!(Test-Path .git -PathType Container) -or (Test-Path .git/objects/info/alternates)) { throw 'Expected standalone Git storage' }
function Get-BloodGitValue {
    $result = git -c core.fsmonitor=false @args
    if ($LASTEXITCODE -ne 0) { throw "Git check failed for $args" }
    $result
}
Assert-BloodRoot (Get-BloodGitValue rev-parse --show-toplevel) $expected
Assert-BloodRoot (Get-BloodGitValue rev-parse --absolute-git-dir) "$expected\.git"
Assert-BloodRoot (Get-BloodGitValue rev-parse --path-format=absolute --git-common-dir) "$expected\.git"
if ((Get-BloodGitValue branch --show-current) -ne 'blood/implementation') { throw 'Unexpected branch' }
if (Get-BloodGitValue remote) { throw 'Remote configured. Stop and report.' }
if (@(Get-BloodGitValue worktree list --porcelain | Where-Object { $_ -like 'worktree *' }).Count -ne 1) { throw 'Unexpected additional worktree' }
Get-BloodGitValue merge-base --is-ancestor f5e15c97029295856b9f1bcbe14d2394710750fc HEAD
"Verified standalone blood-anvil on blood/implementation at $(Get-BloodGitValue rev-parse --short HEAD)"
