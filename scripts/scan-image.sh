#!/bin/bash
set -euo pipefail
IMAGE=${1:-docker-test-automation:local}
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
code=0
# Lint
docker run --rm -i hadolint/hadolint:v2.17.0@sha256:fcfb13bca1f605f3eb57d6afe57feb3451d1d4cbdfee1d3bdeeb3e7275b0f569 < "$REPO_ROOT/Dockerfile" || exit 1
echo "[1/3] OK lint"
# Build
docker build --build-arg REVISION="$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)" --build-arg CREATED="$(date -u +%Y-%m-%dT%H:%M:%SZ)" -t "$IMAGE" "$REPO_ROOT" || exit 1
echo "[2/3] OK build"
# Scan
mkdir -p "$REPO_ROOT/results/scan"
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v trivy-cache:/root/.cache/ -v "$REPO_ROOT/results/scan:/out" -v "$REPO_ROOT/.trivyignore.yaml:/work/.trivyignore.yaml:ro" aquasec/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36 image --timeout 15m --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --ignorefile /work/.trivyignore.yaml --exit-code 1 --format table --output /out/trivy.txt "$IMAGE" || code=$?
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
