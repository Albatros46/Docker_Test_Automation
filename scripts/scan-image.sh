#!/bin/bash
set -euo pipefail
IMAGE=${1:-docker-test-automation:local}
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
code=0
# Lint
docker run --rm -i hadolint/hadolint:v2.17.0@sha256:fcfb13bca1f605f3eb57d6afe57feb3451d1d4cbdfee1d3bdeeb3e7275b0f569 < "$REPO_ROOT/Dockerfile" || { echo "[1/3] FAIL lint"; exit 1; }
echo "[1/3] OK lint"
# Build
docker build --build-arg REVISION="$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)" --build-arg CREATED="$(date -u +%Y-%m-%dT%H:%M:%SZ)" -t "$IMAGE" "$REPO_ROOT" || { echo "[2/3] FAIL build"; exit 1; }
echo "[2/3] OK build"
# Scan
mkdir -p "$REPO_ROOT/results/scan"
# the image archive is large: remove it however the script ends
trap 'rm -f "$REPO_ROOT/results/scan/image.tar"' EXIT
# Trivy reads a saved archive, so the Docker socket is not mounted into the scanner
rm -f "$REPO_ROOT/results/scan/trivy.txt"
docker save -o "$REPO_ROOT/results/scan/image.tar" "$IMAGE" || { echo "[3/3] FAIL scan: docker save failed"; exit 2; }
# Git Bash on Windows would rewrite container paths such as /work/... into C:/Program Files/Git/...,
# so the Trivy call runs with MSYS_NO_PATHCONV=1 and the host paths are given in Windows form (cygpath is absent on Linux CI)
to_host_path() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
SCAN_DIR_HOST="$(to_host_path "$REPO_ROOT/results/scan")"
IGNORE_HOST="$(to_host_path "$REPO_ROOT/.trivyignore.yaml")"
MSYS_NO_PATHCONV=1 docker run --rm -v trivy-cache:/root/.cache/ -v "$SCAN_DIR_HOST:/out" -v "$IGNORE_HOST:/work/.trivyignore.yaml:ro" aquasec/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36 image --input /out/image.tar --timeout 15m --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --ignorefile /work/.trivyignore.yaml --exit-code 1 --format table --output /out/trivy.txt || code=$?
if [ -f "$REPO_ROOT/results/scan/trivy.txt" ]; then
    cat "$REPO_ROOT/results/scan/trivy.txt"
    if [ "$code" -eq 0 ]; then
        echo "[3/3] OK scan"
    else
        echo "[3/3] FAIL scan: HIGH/CRITICAL vulnerabilities found"
    fi
    exit "$code"
else
    echo "[3/3] FAIL scan: Trivy did not produce a report"
    exit 2
fi
