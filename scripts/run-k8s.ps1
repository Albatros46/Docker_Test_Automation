# Runs scripts/run-k8s.sh inside the dta-toolbox container.
# Windows PowerShell 5.1; works from any current directory.
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

# Converts a Windows path to the path seen by Docker Desktop's Linux daemon.
function ConvertTo-DaemonPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $root = [System.IO.Path]::GetPathRoot($fullPath)
    if ([string]::IsNullOrEmpty($root) -or $root.Length -lt 2 -or $root[1] -ne ':') {
        throw "Expected an absolute Windows path with a drive letter: '$Path'."
    }

    $drive = $root[0].ToString().ToLowerInvariant()
    $relative = $fullPath.Substring($root.Length).Replace('\', '/').TrimEnd('/')
    return "/run/desktop/mnt/host/$drive/$relative"
}

$repo = Split-Path -Parent $PSScriptRoot
$code = 1
$totalStart = Get-Date

try {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        throw "Docker CLI was not found. Install Docker Desktop and make sure 'docker' is on PATH."
    }

    Write-Host 'Checking Docker daemon...'
    & docker info | Out-Null
    if ($LASTEXITCODE -ne 0) {
        $code = $LASTEXITCODE
        throw 'Docker daemon is unavailable. Start Docker Desktop and wait for it to finish starting.'
    }

    $daemonRepo = ConvertTo-DaemonPath -Path $repo
    $repoMount = $repo.Replace('\', '/')

    Write-Host 'Building toolbox image...'
    $buildStart = Get-Date
    Push-Location -LiteralPath $repo
    try {
        & docker build -f k8s/toolbox.Dockerfile -t dta-toolbox:local k8s
        $buildCode = $LASTEXITCODE
    }
    finally {
        Pop-Location
    }

    $buildSeconds = [int]((Get-Date) - $buildStart).TotalSeconds
    Write-Host "Build completed in $buildSeconds s."
    if ($buildCode -ne 0) {
        $code = $buildCode
        throw "docker build failed with exit code $buildCode."
    }

    Write-Host "Ensuring Docker network 'kind' exists..."
    & docker network inspect kind | Out-Null
    if ($LASTEXITCODE -ne 0) {
        & docker network create kind | Out-Null
        if ($LASTEXITCODE -ne 0) {
            $code = $LASTEXITCODE
            throw "docker network create kind failed with exit code $code."
        }
    }

    $runArgs = @(
        'run', '--rm',
        '--network', 'kind',
        '-v', '//var/run/docker.sock:/var/run/docker.sock',
        '-v', "${repoMount}:/work",
        '-w', '/work',
        '-e', "HOST_REPO_PATH=$daemonRepo",
        'dta-toolbox:local',
        'bash', 'scripts/run-k8s.sh'
    )

    Write-Host 'Running Kubernetes tests in the toolbox...'
    $runStart = Get-Date
    & docker @runArgs
    $code = $LASTEXITCODE
    $runSeconds = [int]((Get-Date) - $runStart).TotalSeconds
    Write-Host "Toolbox run elapsed: $runSeconds s."

    if ($code -ne 0) {
        throw "scripts/run-k8s.sh failed with exit code $code."
    }
}
catch {
    Write-Host ''
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
}
finally {
    $totalSeconds = [int]((Get-Date) - $totalStart).TotalSeconds
    Write-Host "Total elapsed: $totalSeconds s."
    Write-Host "Exit code: $code"
}

exit $code