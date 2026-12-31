#!/usr/bin/env bash
set -euo pipefail

# Step 1: Change to the repository root
cd "$(dirname "$0")/.."

REPO_HOST="$(pwd -W 2>/dev/null || pwd)"
PY="$(command -v python3 || command -v python)" || true
if [[ -z "$PY" ]]; then
  echo "error: python3 or python is required" >&2
  exit 2
fi

# Step 2: Handle inputs with defaults and validation
ZAP_PROFILE="${ZAP_PROFILE:-baseline}"
if [[ "$ZAP_PROFILE" != "baseline" && "$ZAP_PROFILE" != "full" ]]; then
  echo "error: ZAP_PROFILE must be 'baseline' or 'full'" >&2
  exit 2
fi

ZAP_BREAK="${ZAP_BREAK:-0}"
if [[ "$ZAP_BREAK" != "0" && "$ZAP_BREAK" != "1" ]]; then
  echo "error: ZAP_BREAK must be '0' or '1'" >&2
  exit 2
fi

ZAP_BREAK_ID="${ZAP_BREAK_ID:-10038}"

# Step 3: Target guard (like run-security.ps1: no URL at all is refused too)
if ! grep -qhoE 'http[s]?://[^[:space:]]+' security/zap/*.yaml; then
  echo "No target URL found in security/zap/*.yaml" >&2
  exit 2
fi
if grep -hoE 'http[s]?://[^[:space:]]+' security/zap/*.yaml | grep -vE '^https?://juice-shop:3000(/|\.\*)?$'; then
  echo "refusing: target is not juice-shop" >&2
  exit 2
fi

# Step 4: Cleanup and pre-create
mkdir -p results/zap
find results/zap -type f \( -name "zap-*.json" -o -name "zap-*.html" \) -delete
chmod 0777 results/zap

# Step 5: Always-run cleanup
trap 'docker compose --profile security down' EXIT

# Step 6: Start the target
docker compose --profile security up -d --wait juice-shop

# Step 7: Run ZAP
zap_rc=0
docker compose --profile security run --rm -e ZAP_PROFILE="$ZAP_PROFILE" zap || zap_rc=$?

# Step 8: Gate
gate_rc=1
if [[ -f "results/zap/zap-$ZAP_PROFILE.json" ]]; then
  cmd=("$PY" scripts/zap-gate.py "results/zap/zap-$ZAP_PROFILE.json" security/zap/rules.tsv)
  if [[ "$ZAP_BREAK" -eq 1 ]]; then
    cmd+=(--break "$ZAP_BREAK_ID")
  fi
  if "${cmd[@]}"; then
    gate_rc=0
  else
    gate_rc=$?
  fi
fi

# Step 9: Trivy repo scan
trivy_rc=0
MSYS_NO_PATHCONV=1 docker run --rm -v trivy-cache:/root/.cache/ -v "$REPO_HOST:/src:ro" aquasec/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36 fs --scanners vuln,secret --severity HIGH,CRITICAL --ignore-unfixed --skip-dirs /src/results --skip-dirs /src/.git --timeout 10m --exit-code 1 --format table /src || trivy_rc=$?

# Step 10: Print results
if [[ "$zap_rc" -eq 0 && "$gate_rc" -eq 0 ]]; then
  echo "[zap] OK"
else
  echo "[zap] FAIL (zap exit $zap_rc, gate exit $gate_rc)"
fi

if [[ "$trivy_rc" -eq 0 ]]; then
  echo "[trivy] OK"
else
  echo "[trivy] FAIL (exit $trivy_rc)"
fi

# Step 11: Exit with appropriate status
if [[ "$zap_rc" -ne 0 || "$gate_rc" -ne 0 || "$trivy_rc" -ne 0 ]]; then
  exit 1
else
  exit 0
fi
