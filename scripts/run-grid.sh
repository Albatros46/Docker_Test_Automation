#!/usr/bin/env bash
# Runs the UI tests on Chrome and Firefox through the Selenium Grid (Compose), then the API tests once.
set -euo pipefail

BROWSERS=${BROWSERS:-"chrome firefox"}
RUN_API=${RUN_API:-1}
SKIP_BUILD=${SKIP_BUILD:-0}

validate_browsers() {
    if [ -z "$BROWSERS" ]; then
        echo "ERROR: BROWSERS is empty" >&2
        exit 2
    fi

    for browser in $BROWSERS; do
        if [ "$browser" != "chrome" ] && [ "$browser" != "firefox" ]; then
            echo "ERROR: unknown browser '$browser' in BROWSERS (allowed: chrome firefox)" >&2
            exit 2
        fi
    done

    if [ -z "$(echo "$BROWSERS" | tr -d '[:space:]')" ]; then
        echo "ERROR: BROWSERS contains only whitespace" >&2
        exit 2
    fi
}

validate_browsers

if [ "$RUN_API" != "0" ] && [ "$RUN_API" != "1" ]; then
    echo "ERROR: RUN_API must be 0 or 1 (got '$RUN_API')" >&2
    exit 2
fi

if [ "$SKIP_BUILD" != "0" ] && [ "$SKIP_BUILD" != "1" ]; then
    echo "ERROR: SKIP_BUILD must be 0 or 1 (got '$SKIP_BUILD')" >&2
    exit 2
fi

cd "$(dirname "$0")/.."

GRID_STATUS_URL="http://127.0.0.1:4444/status"
PARALLEL_ARGS=(-Dparallel=methods -DthreadCount=2)
LAST_RC=0

RC_CHROME=0
RC_FIREFOX=0
RC_API=0
RC_FLAKY=0

cleanup() {
    # never with -v: the Maven cache volume dta-m2 must survive
    docker compose down || true
}
trap cleanup EXIT

grid_has_browsers() {
    for b in $BROWSERS; do
        curl -s --max-time 5 "$GRID_STATUS_URL" | jq -e --arg b "$b" '[.value.nodes[].slots[].stereotype.browserName] | index($b) != null' >/dev/null 2>&1 || return 1
    done
    return 0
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
rm -rf results/api results/chrome results/firefox results/allure-api results/allure-chrome results/allure-firefox results/flaky results/allure-flaky
mkdir -p results/api results/chrome results/firefox results/allure-api results/allure-chrome results/allure-firefox results/flaky results/allure-flaky
chmod a+rwx results/api results/chrome results/firefox results/allure-api results/allure-chrome results/allure-firefox results/flaky results/allure-flaky

# 2. build the test image and start the Grid
if [ "$SKIP_BUILD" != "1" ]; then
docker compose build tests
fi
docker compose up -d --wait selenium-hub $BROWSERS

# 3. wait until both browsers have a slot, at most 90 s
waited=0
until grid_has_browsers; do
    if [ "$waited" -ge 90 ]; then
        echo "Grid did not offer the browser slots ($BROWSERS) within 90 s" >&2
        exit 1
    fi
    sleep 3
    waited=$((waited + 3))
done

# 4. UI suite on Chrome and on Firefox, then the API suite once; all three always run
for browser in $BROWSERS; do
    run_suite "ui-$browser" "$browser" "$browser" -Dgroups=ui "${PARALLEL_ARGS[@]}"
    case "$browser" in
    chrome)
        RC_CHROME=$LAST_RC
        ;;
    firefox)
        RC_FIREFOX=$LAST_RC
        ;;
    esac
done


if [ "$RUN_API" = "1" ]; then
    run_suite api api chrome -Dgroups=api
    RC_API=$LAST_RC
fi

# 4b. optional flaky demo (CI flaky_demo input, chrome leg only): retries are on, the normal groups exclude it
if [ "${FLAKY_DEMO:-0}" = "1" ]; then
    run_suite flaky-demo flaky chrome -Dgroups=flaky-demo -DexcludedGroups=
    RC_FLAKY=$LAST_RC
fi

# 5. cleanup runs from the EXIT trap; exit code tells the caller whether anything failed
if [ "$RC_CHROME" -ne 0 ] || [ "$RC_FIREFOX" -ne 0 ] || [ "$RC_API" -ne 0 ] || [ "$RC_FLAKY" -ne 0 ]; then
    exit 1
fi
exit 0
