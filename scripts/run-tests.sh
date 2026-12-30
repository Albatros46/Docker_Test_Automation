
#!/usr/bin/env bash

set -euo pipefail

SUITE="${1:-all}"
IMAGE="docker-test-automation:local"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NETWORK_NAME="dta-net"
SELENIUM_CONTAINER="dta-selenium"
SELENIUM_IMAGE="selenium/standalone-chrome:4.52.0@sha256:3fa985d1a73d1a3ae43c758d546b505b9d73e31ecaffd7a77725f19d1a70edec"

API_EXIT_CODE=0
UI_EXIT_CODE=0

cleanup() {
    echo "Cleaning up..."
    docker rm -f "$SELENIUM_CONTAINER" 2>/dev/null || true
    docker network rm "$NETWORK_NAME" 2>/dev/null || true
}

trap cleanup EXIT

wait_selenium_ready() {
    local timeout=90
    local interval=2
    local elapsed=0
    
    while [ $elapsed -lt $timeout ]; do
        if curl -sf http://localhost:4444/status | grep -Eq '"ready"[[:space:]]*:[[:space:]]*true'; then
            echo "Selenium is ready"
            return 0
        fi
        sleep $interval
        elapsed=$((elapsed + interval))
        echo "Waiting for Selenium... ($elapsed/$timeout s)"
    done
    
    echo "Selenium did not become ready within $timeout seconds"
    exit 1
}

# Validate suite parameter
if [[ ! "$SUITE" =~ ^(api|ui|all)$ ]]; then
    echo "Invalid suite: $SUITE. Must be api, ui, or all"
    exit 1
fi

# Build image
echo "Building Docker image..."
docker build -t "$IMAGE" "$REPO_ROOT"

# Create network if missing
if ! docker network ls --filter "name=^${NETWORK_NAME}$" --format "{{.Name}}" | grep -q "^${NETWORK_NAME}$"; then
    echo "Creating network $NETWORK_NAME..."
    docker network create "$NETWORK_NAME"
fi

# Start Selenium if needed
if [[ "$SUITE" == "ui" || "$SUITE" == "all" ]]; then
    echo "Starting Selenium container..."
    docker rm -f "$SELENIUM_CONTAINER" 2>/dev/null || true
    docker run -d --name "$SELENIUM_CONTAINER" --network "$NETWORK_NAME" --shm-size=2g -p 127.0.0.1:4444:4444 "$SELENIUM_IMAGE"
    wait_selenium_ready
fi

# Run API suite
if [[ "$SUITE" == "api" || "$SUITE" == "all" ]]; then
    echo "Running API tests..."
    API_RESULTS_PATH="$REPO_ROOT/results/api"
    ALLURE_API_PATH="$REPO_ROOT/results/allure-api"
    mkdir -p "$API_RESULTS_PATH"
    mkdir -p "$ALLURE_API_PATH"
    # the container runs as a non-root user with another uid: let it write the reports
    chmod 777 "$API_RESULTS_PATH"
    chmod 777 "$ALLURE_API_PATH"
    
    docker run --rm --network "$NETWORK_NAME" -e API_BASE_URL \
        -v dta-m2:/home/tester/.m2 \
        -v "$API_RESULTS_PATH:/app/target/surefire-reports" \
        -v "$ALLURE_API_PATH:/app/target/allure-results" \
        "$IMAGE" -Dgroups=api || API_EXIT_CODE=$?
fi

# Run UI suite
if [[ "$SUITE" == "ui" || "$SUITE" == "all" ]]; then
    echo "Running UI tests..."
    UI_RESULTS_PATH="$REPO_ROOT/results/ui"
    ALLURE_UI_PATH="$REPO_ROOT/results/allure-ui"
    mkdir -p "$UI_RESULTS_PATH"
    mkdir -p "$ALLURE_UI_PATH"
    chmod 777 "$UI_RESULTS_PATH"
    chmod 777 "$ALLURE_UI_PATH"
    
    docker run --rm --network "$NETWORK_NAME" -v dta-m2:/home/tester/.m2 \
        -e SELENIUM_URL=http://dta-selenium:4444 \
        -v "$UI_RESULTS_PATH:/app/target/surefire-reports" \
        -v "$ALLURE_UI_PATH:/app/target/allure-results" \
        "$IMAGE" -Dgroups=ui || UI_EXIT_CODE=$?
fi

# Print summary
if [[ "$SUITE" == "api" || "$SUITE" == "all" ]]; then
    if [ $API_EXIT_CODE -eq 0 ]; then
        echo "API suite: PASSED (exit code: $API_EXIT_CODE)"
    else
        echo "API suite: FAILED (exit code: $API_EXIT_CODE)"
    fi
fi

if [[ "$SUITE" == "ui" || "$SUITE" == "all" ]]; then
    if [ $UI_EXIT_CODE -eq 0 ]; then
        echo "UI suite: PASSED (exit code: $UI_EXIT_CODE)"
    else
        echo "UI suite: FAILED (exit code: $UI_EXIT_CODE)"
    fi
fi

# Exit with failure if any suite failed
if [ $API_EXIT_CODE -ne 0 ] || [ $UI_EXIT_CODE -ne 0 ]; then
    exit 1
fi

exit 0
