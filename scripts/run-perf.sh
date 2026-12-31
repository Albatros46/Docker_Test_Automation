#!/usr/bin/env bash
# Runs one Gatling performance profile against the local restful-booker (Compose profile perf). Exit 0 = assertions passed, 2 = refused or bad input, other = Gatling exit code.
set -euo pipefail

cd "$(dirname "$0")/.."

PERF_PROFILE=${PERF_PROFILE:-smoke}
case "$PERF_PROFILE" in
  smoke)
    PERF_SIMULATION=com.servet.perf.SmokeSimulation
    ;;
  load)
    PERF_SIMULATION=com.servet.perf.LoadSimulation
    ;;
  spike)
    PERF_SIMULATION=com.servet.perf.SpikeSimulation
    ;;
  *)
    echo "ERROR: unknown PERF_PROFILE '$PERF_PROFILE' (allowed: smoke load spike)" >&2
    exit 2
    ;;
esac
export PERF_SIMULATION

PERF_BASE_URL=${PERF_BASE_URL:-http://booker:3001}
host=$(printf '%s' "$PERF_BASE_URL" | sed 's#^[a-zA-Z]*://##' | cut -d/ -f1 | cut -d: -f1)

case "$host" in
  localhost|127.0.0.1|booker|booker-debug)
    ;;
  *)
    if [ "${PERF_ALLOW_REMOTE:-}" != "1" ]; then
      echo "REFUSED: base URL '$PERF_BASE_URL' is not the local restful-booker. Performance tests never run against public sites." >&2
      exit 2
    fi
    ;;
esac

if [ "${PERF_BREAK:-}" = "1" ]; then
  export PERF_P95_MS=1
fi

mkdir -p results/gatling
chmod 777 results/gatling

cleanup() {
  docker compose --profile perf down
}
trap cleanup EXIT

docker compose --profile perf up -d --wait booker

set +e
docker compose --profile perf run --rm --build gatling
rc=$?
set -e

echo "PROFILE $PERF_PROFILE: exit $rc"
exit $rc
