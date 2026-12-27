# Manual live screen-reader evidence tracker (task 11.02).
# Creates a template for operator-completed Narrator/NVDA checks and validates
# an explicit evidence file. Never auto-marks manual checks as passed: without
# completed operator evidence this script exits 2 (blocked manual gap).
param(
    [string]$Fixture = '',
    [string]$OutputDir = '',
    [string]$EvidenceFile = ''
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'quality_common.ps1')

if ([string]::IsNullOrWhiteSpace($Fixture)) { $Fixture = Join-Path (Get-QualityFixtureRoot) 'screen_reader_checklist.txt' }
if ([string]::IsNullOrWhiteSpace($OutputDir)) { $OutputDir = Join-Path (Get-QualityDefaultOutputRoot) 'manual' }
$OutputDir = Ensure-QualityDirectory $OutputDir
$fixtureData = Read-QualityPipeFixture -Path $Fixture -ExpectedFields 4
$items = @()
foreach ($row in $fixtureData.rows) {
    $f = $row.fields
    $items += [pscustomobject]@{ id = $f[0]; expectation = $f[1]; evidence = $f[2]; notes = $f[3] }
}

$templatePath = Join-Path $OutputDir 'screen_reader_evidence_template.md'
$template = New-Object System.Collections.Generic.List[string]
$template.Add('# Manual live screen-reader evidence (task 11.02)')
$template.Add('')
$template.Add('Operator runs the integrated Blood executable with Narrator or NVDA on an interactive Windows desktop.')
$template.Add('Complete each row in a copy of this file using the pipe format:')
$template.Add('')
$template.Add('    id | pass/fail/blocked | operator name | YYYY-MM-DD | evidence reference')
$template.Add('')
$template.Add('A pass row requires a non-empty operator, date, and evidence reference. Automation never marks these passed.')
$template.Add('')
foreach ($item in $items) {
    $template.Add("- [ ] $($item.id): $($item.expectation) (evidence: $($item.evidence); notes: $($item.notes))")
}
$template.Add('')
$template.Add('Result: unverified until an operator records pass rows and live evidence.')
Write-QualityUtf8 -Path $templatePath -Text (($template -join [Environment]::NewLine) + [Environment]::NewLine)

if ([string]::IsNullOrWhiteSpace($EvidenceFile)) {
    Write-Output "BLOCKED: manual live screen-reader evidence is unverified."
    Write-Output "Template written to $templatePath"
    exit 2
}
if (-not (Test-Path -LiteralPath $EvidenceFile)) {
    Write-Error "Evidence file not found: $EvidenceFile"
    exit 1
}
$required = @{}
foreach ($item in $items) { $required[$item.id] = $item }
$seen = @{}
$lines = New-Object System.Collections.Generic.List[string]
$anyFail = $false
$anyPending = $false
$lineNumber = 0
foreach ($raw in [System.IO.File]::ReadAllLines($EvidenceFile)) {
    $lineNumber++
    $line = $raw.Trim()
    if ($line.Length -eq 0 -or $line.StartsWith('#')) { continue }
    $fields = @($line.Split('|') | ForEach-Object { $_.Trim() })
    if ($fields.Count -lt 5) { $anyFail = $true; $lines.Add("line ${lineNumber}: expected 5 pipe fields"); continue }
    $id = $fields[0]
    $result = $fields[1].ToLowerInvariant()
    if (-not $required.ContainsKey($id)) { $anyFail = $true; $lines.Add("line ${lineNumber}: unknown checklist id $id"); continue }
    if ($seen.ContainsKey($id)) { $anyFail = $true; $lines.Add("line ${lineNumber}: duplicate id $id"); continue }
    $seen[$id] = $true
    if ($result -eq 'pass') {
        if ([string]::IsNullOrWhiteSpace($fields[2]) -or [string]::IsNullOrWhiteSpace($fields[3]) -or [string]::IsNullOrWhiteSpace($fields[4])) {
            $anyFail = $true
            $lines.Add("${id}: pass requires operator, date and evidence reference")
        } else {
            $lines.Add("${id}: pass (operator=$($fields[2]) date=$($fields[3]) evidence=$($fields[4]))")
        }
    } elseif ($result -eq 'fail') {
        $anyFail = $true
        $lines.Add("${id}: fail")
    } else {
        $anyPending = $true
        $lines.Add("${id}: blocked/pending")
    }
}
foreach ($id in $required.Keys) {
    if (-not $seen.ContainsKey($id)) { $anyPending = $true; $lines.Add("${id}: missing/unverified") }
}
$summary = [ordered]@{
    kind = 'manual-screen-reader-evidence'
    fixture = $Fixture
    evidenceFile = $EvidenceFile
    total = $required.Count
    recorded = $seen.Count
    anyFailure = $anyFail
    anyPending = $anyPending
    details = $lines.ToArray()
}
$summaryPath = Join-Path $OutputDir 'manual_evidence_result.json'
Write-QualityJson -Path $summaryPath -Object $summary
foreach ($line in $lines) { Write-Output $line }
Write-Output "Manual evidence summary written to $summaryPath"
if ($anyFail) { exit 1 }
if ($anyPending) { exit 2 }
exit 0
