# Runs one Gatling performance profile against the local restful-booker (Compose profile perf). Windows PowerShell 5.1. Exit 0 = assertions passed, 2 = refused or bad input, other = Gatling exit code.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'

Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)

if (Test-Path -LiteralPath 'Env:PERF_PROFILE') {
    $profileName = $env:PERF_PROFILE
} else {
    $profileName = 'smoke'
}

if (@('smoke', 'load', 'spike') -notcontains $profileName) {
    Write-Error "ERROR: unknown PERF_PROFILE '$profileName' (allowed: smoke load spike)" -ErrorAction Continue
    exit 2
}

if ($profileName -eq 'smoke') {
    $simulation = 'com.servet.perf.SmokeSimulation'
} elseif ($profileName -eq 'load') {
    $simulation = 'com.servet.perf.LoadSimulation'
} elseif ($profileName -eq 'spike') {
    $simulation = 'com.servet.perf.SpikeSimulation'
}

if (Test-Path -LiteralPath 'Env:PERF_BASE_URL') {
    $baseUrl = $env:PERF_BASE_URL
} else {
    $baseUrl = 'http://booker:3001'
}

try {
    $parsedUrl = [System.Uri]$baseUrl
    $baseHost = $parsedUrl.Host
} catch {
    Write-Error "REFUSED: base URL '$baseUrl' is not the local restful-booker. Performance tests never run against public sites." -ErrorAction Continue
    exit 2
}

if ((@('localhost', '127.0.0.1', 'booker', 'booker-debug') -notcontains $baseHost) -and ($env:PERF_ALLOW_REMOTE -ne '1')) {
    Write-Error "REFUSED: base URL '$baseUrl' is not the local restful-booker. Performance tests never run against public sites." -ErrorAction Continue
    exit 2
}

if ($env:PERF_BREAK -eq '1') {
    $env:PERF_P95_MS = '1'
}

New-Item -ItemType Directory -Force -Path 'results\gatling' | Out-Null

$env:PERF_SIMULATION = $simulation

$upFailed = $false
$rc = 0
try {
    docker compose --profile perf up -d --wait booker
    if ($LASTEXITCODE -ne 0) {
        $upFailed = $true
    } else {
        docker compose --profile perf run --rm --build gatling
        $rc = $LASTEXITCODE
    }
} finally {
    docker compose --profile perf down
    Remove-Item -LiteralPath 'Env:PERF_SIMULATION' -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath 'Env:PERF_P95_MS' -ErrorAction SilentlyContinue
}

if ($upFailed) {
    exit 1
}

Write-Host "PROFILE ${profileName}: exit $rc"
exit $rc
