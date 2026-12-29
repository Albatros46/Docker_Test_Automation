#!/usr/bin/env bash
# Runs the UI tests on Chrome and Firefox through the Selenium Grid (Compose), then the API tests once.
set -euo pipefail

cd "$(dirname "$0")/.."

GRID_STATUS_URL="http://127.0.0.1:4444/status"
PARALLEL_ARGS=(-Dparallel=methods -DthreadCount=2)
RC_CHROME=0
RC_FIREFOX=0
RC_API=0
LAST_RC=0

cleanup() {
    # never with -v: the Maven cache volume dta-m2 must survive
    docker compose down || true
}
trap cleanup EXIT

grid_has_both_browsers() {
    curl -s --max-time 5 "$GRID_STATUS_URL" \
        | jq -e '[.value.nodes[].slots[].stereotype.browserName] | (index("chrome") != null) and (index("firefox") != null)' \
        >/dev/null 2>&1
}

# run_suite <label> <results folder> <browser> <maven args...>; sets LAST_RC
run_suite() {
    local label="$1"
    local results="$2"
    local browser="$3"
    shift 3
    local start end rc status
    start=$(date +%s)
    set +e
    RESULTS_DIR="$results" BROWSER="$browser" docker compose run --rm -e "BROWSER=$browser" tests "$@"
    rc=$?
    set -e
    end=$(date +%s)
    if [ "$rc" -eq 0 ]; then status=PASSED; else status=FAILED; fi
    echo "SUITE $label: $status (exit $rc, $((end - start)) s)"
    LAST_RC=$rc
}

# 1. old reports go away (stale reports from earlier runs must not be mixed in)
rm -rf results/api results/chrome results/firefox
mkdir -p results/api results/chrome results/firefox
chmod a+rwx results/api results/chrome results/firefox

# 2. build the test image and start the Grid
docker compose build tests
docker compose up -d --wait selenium-hub chrome firefox

# 3. wait until both browsers have a slot, at most 90 s
waited=0
until grid_has_both_browsers; do
    if [ "$waited" -ge 90 ]; then
        echo "Grid did not offer chrome and firefox slots within 90 s" >&2
        exit 1
    fi
    sleep 3
    waited=$((waited + 3))
done

# 4. UI suite on Chrome and on Firefox, then the API suite once; all three always run
run_suite ui-chrome chrome chrome -Dgroups=ui "${PARALLEL_ARGS[@]}"
RC_CHROME=$LAST_RC

run_suite ui-firefox firefox firefox -Dgroups=ui "${PARALLEL_ARGS[@]}"
RC_FIREFOX=$LAST_RC

run_suite api api chrome -Dgroups=api
RC_API=$LAST_RC

# 5. cleanup runs from the EXIT trap; exit code tells the caller whether anything failed
if [ "$RC_CHROME" -ne 0 ] || [ "$RC_FIREFOX" -ne 0 ] || [ "$RC_API" -ne 0 ]; then
    exit 1
fi
exit 0
