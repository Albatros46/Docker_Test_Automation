#!/usr/bin/env bash

set -euo pipefail
shopt -s nullglob

# Check for arguments
if [ $# -eq 0 ]; then
  echo "Usage: $0 results/allure-chrome results/allure-firefox results/allure-api" >&2
  exit 2
fi

# Define paths
REPO_ROOT=$(dirname "$(dirname "$(readlink -f "$0")")")
ALLURE_MERGED="$REPO_ROOT/results/allure-merged"
ALLURE_HISTORY="$REPO_ROOT/results/allure-history"
ALLURE_REPORT="$REPO_ROOT/results/allure-report"

# Delete and recreate results/allure-merged and results/allure-report
rm -rf "$ALLURE_MERGED" "$ALLURE_REPORT"
mkdir -p "$ALLURE_MERGED" "$ALLURE_REPORT"
chmod 777 "$ALLURE_MERGED" "$ALLURE_REPORT"

# Merge results
for RESULT_DIR in "$@"; do
  if [ ! -d "$RESULT_DIR" ]; then
    echo "Error: $RESULT_DIR does not exist" >&2
    exit 2
  fi
  for FILE in "$RESULT_DIR"/*; do
    if [ "$FILE" == "$RESULT_DIR/environment.properties" ] && [ -e "$ALLURE_MERGED/environment.properties" ]; then
      continue
    fi
    cp "$FILE" "$ALLURE_MERGED"
  done
done

# Copy categories.json
cp "$REPO_ROOT/src/test/resources/categories.json" "$ALLURE_MERGED"

# Copy history if it exists
if [ -d "$ALLURE_HISTORY" ]; then
  cp -r "$ALLURE_HISTORY" "$ALLURE_MERGED/history"
fi

# Generate report
docker run --rm --entrypoint mvn -v dta-m2:/home/tester/.m2 -v "$ALLURE_MERGED:/app/target/allure-results" -v "$ALLURE_REPORT:/app/target/site/allure-maven-plugin" docker-test-automation:local -B -Dmaven.repo.local=/home/tester/.m2/repository allure:report

# Replace history
if [ -d "$ALLURE_REPORT/history" ]; then
  rm -rf "$ALLURE_HISTORY"
  cp -r "$ALLURE_REPORT/history" "$ALLURE_HISTORY"
else
  echo "Warning: results/allure-report/history does not exist" >&2
fi

# Print report location
echo "Allure report available at: $ALLURE_REPORT/index.html"