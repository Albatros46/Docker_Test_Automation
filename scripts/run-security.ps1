$ErrorActionPreference = 'Stop'

Set-Location $PSScriptRoot\..

$ZAP_PROFILE = $env:ZAP_PROFILE
if ([string]::IsNullOrEmpty($ZAP_PROFILE)) {
    $ZAP_PROFILE = 'baseline'
}
$ZAP_BREAK = $env:ZAP_BREAK
if ([string]::IsNullOrEmpty($ZAP_BREAK)) {
    $ZAP_BREAK = '0'
}
$ZAP_BREAK_ID = $env:ZAP_BREAK_ID
if ([string]::IsNullOrEmpty($ZAP_BREAK_ID)) {
    $ZAP_BREAK_ID = 10038
}

if ($ZAP_PROFILE -notin @('baseline', 'full')) {
    [Console]::Error.WriteLine("Invalid ZAP_PROFILE value. Must be 'baseline' or 'full'.")
    exit 2
}

if ($ZAP_BREAK -notin @(0, 1)) {
    [Console]::Error.WriteLine("Invalid ZAP_BREAK value. Must be 0 or 1.")
    exit 2
}

$urls = Select-String -Pattern 'https?://[^/\s]+' -Path 'security/zap/*.yaml' -AllMatches

if ($urls.Matches.Count -eq 0) {
    [Console]::Error.WriteLine("No target URL found in security/zap/*.yaml")
    exit 2
}

foreach ($url in $urls.Matches) {
    if ($url.Value -notmatch '^https?://juice-shop:3000(/|\.\*)?$') {
        [Console]::Error.WriteLine("refusing: target is not juice-shop")
        exit 2
    }
}

New-Item -ItemType Directory -Force results/zap
Get-ChildItem -Path results/zap -Filter zap-*.json | Remove-Item -Force
Get-ChildItem -Path results/zap -Filter zap-*.html | Remove-Item -Force

$zapRc = 1
try {
    docker compose --profile security up -d --wait juice-shop
    docker compose --profile security run --rm zap
    $zapRc = $LASTEXITCODE
} finally {
    docker compose --profile security down
}

$report = "results/zap/zap-$ZAP_PROFILE.json"
if (Test-Path -Path $report) {
    $gateArgs = @('scripts/zap-gate.py', $report, 'security/zap/rules.tsv')
    if ($ZAP_BREAK -eq '1') {
        $gateArgs += '--break'
        $gateArgs += $ZAP_BREAK_ID
    }
    & python @gateArgs
    $gateRc = $LASTEXITCODE
} else {
    $gateRc = 1
}

docker run --rm -v trivy-cache:/root/.cache/ -v "$($PWD.Path):/src:ro" aquasec/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36 fs --scanners vuln,secret --severity HIGH,CRITICAL --ignore-unfixed --skip-dirs /src/results --skip-dirs /src/.git --timeout 10m --exit-code 1 --format table /src
$trivyRc = $LASTEXITCODE

if ($zapRc -eq 0 -and $gateRc -eq 0) {
    Write-Output "[zap] OK"
} else {
    Write-Output "[zap] FAIL (zap exit $zapRc, gate exit $gateRc)"
}

if ($trivyRc -eq 0) {
    Write-Output "[trivy] OK"
} else {
    Write-Output "[trivy] FAIL (exit $trivyRc)"
}

if ($zapRc -ne 0 -or $gateRc -ne 0 -or $trivyRc -ne 0) {
    exit 1
} else {
    exit 0
}
