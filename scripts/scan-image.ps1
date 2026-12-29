param([string]$Image='docker-test-automation:local')
$ErrorActionPreference='Continue'
$RepoRoot = Split-Path -Parent $PSScriptRoot
$IgnoreFile = Join-Path $RepoRoot '.trivyignore.yaml'
# Lint
Get-Content -Raw (Join-Path $RepoRoot 'Dockerfile') | docker run --rm -i hadolint/hadolint:v2.17.0@sha256:fcfb13bca1f605f3eb57d6afe57feb3451d1d4cbdfee1d3bdeeb3e7275b0f569
if ($LASTEXITCODE -ne 0) { Write-Output '[1/3] FAIL lint'; exit 1 }
Write-Output '[1/3] OK lint'
# Build
$Revision = git -C $RepoRoot rev-parse --short HEAD 2>$null; if ($LASTEXITCODE -ne 0 -or -not $Revision) { $Revision = 'unknown' }
$Created = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
docker build --build-arg "REVISION=$Revision" --build-arg "CREATED=$Created" -t $Image $RepoRoot
if ($LASTEXITCODE -ne 0) { Write-Output '[2/3] FAIL build'; exit 1 }
Write-Output '[2/3] OK build'
# Scan
$ScanDir = Join-Path $RepoRoot 'results\scan'
New-Item -ItemType Directory -Force -Path $ScanDir | Out-Null
# Trivy reads a saved archive, so the Docker socket is not mounted into the scanner
$ImageTar = Join-Path $ScanDir 'image.tar'
Remove-Item -LiteralPath (Join-Path $ScanDir 'trivy.txt') -Force -ErrorAction SilentlyContinue
docker save -o $ImageTar $Image
if ($LASTEXITCODE -ne 0) { Write-Output '[3/3] FAIL scan: docker save failed'; exit 2 }
docker run --rm -v "${ScanDir}:/out" -v "${IgnoreFile}:/work/.trivyignore.yaml:ro" -v trivy-cache:/root/.cache/ aquasec/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36 image --input /out/image.tar --timeout 15m --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --ignorefile /work/.trivyignore.yaml --exit-code 1 --format table --output /out/trivy.txt
$code = $LASTEXITCODE
# the image archive is large: remove it before the script ends
Remove-Item -LiteralPath $ImageTar -Force -ErrorAction SilentlyContinue
if (Test-Path $ScanDir/trivy.txt) {
    Get-Content $ScanDir/trivy.txt
    if ($code -eq 0) {
        Write-Output '[3/3] OK scan'
    } else {
        Write-Output '[3/3] FAIL scan: HIGH/CRITICAL vulnerabilities found'
    }
    exit $code
} else {
    Write-Output '[3/3] FAIL scan: Trivy did not produce a report'
    exit 2
}
