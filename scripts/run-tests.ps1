
[CmdletBinding()]
param(
    [Parameter()]
    [ValidateSet('api','ui','all')]
    [string]$Suite = 'all',
    
    [Parameter()]
    [string]$Image = 'docker-test-automation:local'
)

# Native docker calls are checked through $LASTEXITCODE; 'Stop' would turn their stderr output into terminating errors in PowerShell 5.1
$ErrorActionPreference = 'Continue'

$repoRoot = Split-Path -Parent $PSScriptRoot
$networkName = 'dta-net'
$seleniumContainer = 'dta-selenium'
$seleniumImage = 'selenium/standalone-chrome:4.52.0@sha256:3fa985d1a73d1a3ae43c758d546b505b9d73e31ecaffd7a77725f19d1a70edec'

$apiExitCode = 0
$uiExitCode = 0

function Wait-SeleniumReady {
    param([int]$TimeoutSeconds = 90)
    
    $elapsed = 0
    $interval = 2
    
    while ($elapsed -lt $TimeoutSeconds) {
        try {
            $response = Invoke-RestMethod -Uri "http://localhost:4444/status" -TimeoutSec 5 -ErrorAction SilentlyContinue
            if ($response.value.ready -eq $true) {
                Write-Host "Selenium is ready"
                return
            }
        } catch {
            # Continue waiting
        }
        Start-Sleep -Seconds $interval
        $elapsed += $interval
        Write-Host "Waiting for Selenium... ($elapsed/$TimeoutSeconds s)"
    }
    
    throw "Selenium did not become ready within $TimeoutSeconds seconds"
}

try {
    # Build image
    Write-Host "Building Docker image..."
    docker build -t $Image $repoRoot
    if ($LASTEXITCODE -ne 0) {
        throw "Docker build failed with exit code $LASTEXITCODE"
    }
    
    # Create network if missing
    $existingNetwork = docker network ls --filter "name=^${networkName}$" --format "{{.Name}}"
    if (-not $existingNetwork) {
        Write-Host "Creating network $networkName..."
        docker network create $networkName | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Could not create network $networkName" }
    }
    
    # Start Selenium if needed
    if ($Suite -eq 'ui' -or $Suite -eq 'all') {
        Write-Host "Starting Selenium container..."
        docker rm -f $seleniumContainer 2>$null | Out-Null
        docker run -d --name $seleniumContainer --network $networkName --shm-size=2g -p 127.0.0.1:4444:4444 $seleniumImage | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Could not start the Selenium container' }
        Wait-SeleniumReady -TimeoutSeconds 90
    }
    
    # Run API suite
    if ($Suite -eq 'api' -or $Suite -eq 'all') {
        Write-Host "Running API tests..."
        $apiResultsPath = Join-Path $repoRoot "results\api"
        $allureApiPath = Join-Path $repoRoot "results\allure-api"
        New-Item -ItemType Directory -Force -Path $apiResultsPath | Out-Null
        New-Item -ItemType Directory -Force -Path $allureApiPath | Out-Null
        
        docker run --rm --network $networkName -v dta-m2:/home/tester/.m2 `
            -v "${apiResultsPath}:/app/target/surefire-reports" `
            -v "${allureApiPath}:/app/target/allure-results" `
            -e API_BASE_URL `
            $Image -Dgroups=api
        $apiExitCode = $LASTEXITCODE
    }
    
    # Run UI suite
    if ($Suite -eq 'ui' -or $Suite -eq 'all') {
        Write-Host "Running UI tests..."
        $uiResultsPath = Join-Path $repoRoot "results\ui"
        $allureUiPath = Join-Path $repoRoot "results\allure-ui"
        New-Item -ItemType Directory -Force -Path $uiResultsPath | Out-Null
        New-Item -ItemType Directory -Force -Path $allureUiPath | Out-Null
        
        docker run --rm --network $networkName -v dta-m2:/home/tester/.m2 `
            -e SELENIUM_URL=http://dta-selenium:4444 `
            -v "${uiResultsPath}:/app/target/surefire-reports" `
            -v "${allureUiPath}:/app/target/allure-results" `
            $Image -Dgroups=ui
        $uiExitCode = $LASTEXITCODE
    }
    
} finally {
    # Cleanup
    Write-Host "Cleaning up..."
    docker rm -f $seleniumContainer 2>$null
    docker network rm $networkName 2>$null
}

# Print summary
if ($Suite -eq 'api' -or $Suite -eq 'all') {
    $apiStatus = if ($apiExitCode -eq 0) { "PASSED" } else { "FAILED" }
    Write-Host "API suite: $apiStatus (exit code: $apiExitCode)"
}

if ($Suite -eq 'ui' -or $Suite -eq 'all') {
    $uiStatus = if ($uiExitCode -eq 0) { "PASSED" } else { "FAILED" }
    Write-Host "UI suite: $uiStatus (exit code: $uiExitCode)"
}

# Exit with failure if any suite failed
if ($apiExitCode -ne 0 -or $uiExitCode -ne 0) {
    exit 1
}

exit 0
