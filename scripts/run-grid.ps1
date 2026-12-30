# Runs the UI tests on Chrome and Firefox through the Selenium Grid (Compose), then the API tests once.
# Windows PowerShell 5.1. Every suite always runs; exit 1 if any suite failed.
[CmdletBinding()]
param()

$ErrorActionPreference = 'Continue'
Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)

$gridStatusUrl = 'http://127.0.0.1:4444/status'
$parallelArgs = @('-Dparallel=methods', '-DthreadCount=2')

function Test-GridHasBrowsers {
    param(
        [string[]]$Browsers
    )
    try {
        $status = Invoke-RestMethod -Uri $gridStatusUrl -TimeoutSec 5
        $names = @()
        foreach ($node in $status.value.nodes) {
            foreach ($slot in $node.slots) {
                $names += $slot.stereotype.browserName
            }
        }
        foreach ($browser in $Browsers) {
            if (-not ($names -contains $browser)) {
                return $false
            }
        }
        return $true
    } catch {
        return $false
    }
}

# Runs one suite and returns its exit code. Compose interpolates RESULTS_DIR and BROWSER from the
# environment, so they are set here and removed again afterwards.
function Invoke-Suite {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string]$Results,
        [Parameter(Mandatory = $true)][string]$Browser,
        [Parameter(Mandatory = $true)][string[]]$MavenArgs
    )
    $start = Get-Date
    $env:RESULTS_DIR = $Results
    $env:BROWSER = $Browser
    $dockerArgs = @('compose', 'run', '--rm', '-e', "BROWSER=$Browser", 'tests') + $MavenArgs
    & docker @dockerArgs | Out-Host
    $rc = $LASTEXITCODE
    Remove-Item Env:RESULTS_DIR -ErrorAction SilentlyContinue
    Remove-Item Env:BROWSER -ErrorAction SilentlyContinue
    $seconds = [int]((Get-Date) - $start).TotalSeconds
    if ($rc -eq 0) { $status = 'PASSED' } else { $status = 'FAILED' }
    Write-Host "SUITE ${Label}: $status (exit $rc, $seconds s)"
    return $rc
}

$failed = $false
$rcChrome = 0
$rcFirefox = 0
$rcApi = 0
$rcFlaky = 0

# Validate optional environment settings
if ([string]::IsNullOrWhiteSpace($env:BROWSERS)) {
    $BROWSERS = 'chrome firefox'
} else {
    $allowed = @('chrome', 'firefox')
    $BROWSERS = $env:BROWSERS
    $BROWSERS = $BROWSERS -split ' '
    foreach ($b in $BROWSERS) {
        if ($allowed -notcontains $b) {
            Write-Error "ERROR: unknown browser '$b' in BROWSERS (allowed: chrome firefox)"
            exit 2
        }
    }
}

if ([string]::IsNullOrWhiteSpace($env:RUN_API)) {
    $RUN_API = '1'
} else {
    if ($env:RUN_API -ne '0' -and $env:RUN_API -ne '1') {
        Write-Error "ERROR: RUN_API must be '0' or '1'"
        exit 2
    }
    $RUN_API = $env:RUN_API
}

if ([string]::IsNullOrWhiteSpace($env:SKIP_BUILD)) {
    $SKIP_BUILD = '0'
} else {
    if ($env:SKIP_BUILD -ne '0' -and $env:SKIP_BUILD -ne '1') {
        Write-Error "ERROR: SKIP_BUILD must be '0' or '1'"
        exit 2
    }
    $SKIP_BUILD = $env:SKIP_BUILD
}

try {
    # 1. old reports go away (stale reports from earlier runs must not be mixed in)
    foreach ($dir in @('api', 'chrome', 'firefox', 'allure-api', 'allure-chrome', 'allure-firefox', 'flaky', 'allure-flaky')) {
        $path = Join-Path 'results' $dir
        if (Test-Path -LiteralPath $path) {
            Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction Stop
        }
        New-Item -ItemType Directory -Force -Path $path | Out-Null
    }

    # 2. build the test image and start the Grid
    if ($SKIP_BUILD -eq '1') {
        Write-Host "Skipping docker compose build tests"
    } else {
        docker compose build tests | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "docker compose build failed with exit code $LASTEXITCODE" }
    }
    docker compose up -d --wait selenium-hub chrome firefox | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "docker compose up failed with exit code $LASTEXITCODE" }

    # 3. wait until both browsers have a slot, at most 90 s
    $gridBrowsers = $BROWSERS -split ' '
    $waited = 0
    while (-not (Test-GridHasBrowsers -Browsers $gridBrowsers)) {
        if ($waited -ge 90) {
            throw 'Grid did not offer the requested browser slots within 90 s'
        }
        Start-Sleep -Seconds 3
        $waited += 3
    }

    # 4. UI suite on Chrome and on Firefox, then the API suite once; all three always run
    $uiBrowsers = $BROWSERS -split ' '
    foreach ($browser in $uiBrowsers) {
        $rc = Invoke-Suite -Label "ui-$browser" -Results $browser -Browser $browser -MavenArgs (@('-Dgroups=ui') + $parallelArgs)
        if ($browser -eq 'chrome') { $rcChrome = $rc }
        if ($browser -eq 'firefox') { $rcFirefox = $rc }
    }
    if ($RUN_API -eq '1') {
        $rcApi = Invoke-Suite -Label 'api' -Results 'api' -Browser 'chrome' -MavenArgs @('-Dgroups=api')
    }
    if ($env:FLAKY_DEMO -eq '1') {
        $rcFlaky = Invoke-Suite -Label 'flaky-demo' -Results 'flaky' -Browser 'chrome' -MavenArgs @('-Dgroups=flaky-demo', '-DexcludedGroups=')
    }
} catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    $failed = $true
} finally {
    # 5. always stop the Grid; never with -v, the Maven cache volume dta-m2 must survive
    docker compose down | Out-Host
}

if ($failed -or $rcChrome -ne 0 -or $rcFirefox -ne 0 -or $rcApi -ne 0 -or $rcFlaky -ne 0) {
    exit 1
}
exit 0
