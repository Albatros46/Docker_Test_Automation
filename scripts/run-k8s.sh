#!/usr/bin/env bash
set -euo pipefail

# Inputs
HOST_REPO_PATH=${HOST_REPO_PATH:-}
KIND_CLUSTER=${KIND_CLUSTER:-dta}
GRID_CHART_TGZ=${GRID_CHART_TGZ:-/work/results/_chart/selenium-grid-0.63.0.tgz}

# Constants
CHART_URL=https://github.com/SeleniumHQ/docker-selenium/releases/download/selenium-grid-0.63.0/selenium-grid-0.63.0.tgz
CHART_SHA256=f47179a0854a25b3aea578cc11205e324e3af8773ced371f1cf17ed635bb90ce
TOOLBOX_IMAGE=dta-toolbox:local
TEST_IMAGE=docker-test-automation:local

# Export KUBECONFIG
export KUBECONFIG=/root/.kube/config

# Steps
echo "== 1/8 Cluster"
if ! kind get clusters | grep -q "^$KIND_CLUSTER$"; then
    mkdir -p /work/results/_render /work/results/k8s
    sed -e "s|__RESULTS_DIR__|${HOST_REPO_PATH}/results/k8s|" k8s/kind-config.yaml > /work/results/_render/kind.yaml
    kind create cluster --name "$KIND_CLUSTER" --config /work/results/_render/kind.yaml --wait 5m
    mkdir -p /root/.kube
    kind get kubeconfig --internal --name "$KIND_CLUSTER" > /root/.kube/config
    kubectl apply -f k8s/namespace.yaml
    kubectl apply -f k8s/data-pvc.yaml
fi
# Always: kubeconfig, namespace and PVC (idempotent, also when the cluster already exists)
mkdir -p /root/.kube
kind get kubeconfig --internal --name "$KIND_CLUSTER" > /root/.kube/config
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/data-pvc.yaml

echo "== 2/8 Test image"
docker build -t docker-test-automation:local /work
kind load docker-image docker-test-automation:local --name "$KIND_CLUSTER"
kind load docker-image dta-toolbox:local --name "$KIND_CLUSTER"

echo "== 3/8 Grid chart"
if [ ! -f "$GRID_CHART_TGZ" ]; then
    mkdir -p $(dirname "$GRID_CHART_TGZ")
    curl -fsSL "$CHART_URL" -o "$GRID_CHART_TGZ"
fi
# Checked on every run, also when the archive was already there
if ! echo "$CHART_SHA256  $GRID_CHART_TGZ" | sha256sum -c -; then
    rm -f "$GRID_CHART_TGZ"
    exit 1
fi
helm upgrade --install dta "$GRID_CHART_TGZ" --namespace dta -f k8s/grid-values.yaml --wait --timeout 10m

echo "== 4/8 Grid ready"
kubectl -n dta delete pod dta-grid-probe --ignore-not-found
PROBE=$'import json, time, urllib.request\nstart = time.time()\nwhile time.time() - start < 240:\n    d = json.load(urllib.request.urlopen("http://dta-selenium-hub.dta.svc.cluster.local:4444/status"))["value"]\n    browsers = {s["stereotype"]["browserName"] for n in d["nodes"] for s in n["slots"]}\n    if d["ready"] and {"chrome", "firefox"} <= browsers:\n        print("grid ready", sorted(browsers))\n        raise SystemExit(0)\n    time.sleep(3)\nprint("grid not ready")\nraise SystemExit(1)'
kubectl -n dta run dta-grid-probe --image="$TOOLBOX_IMAGE" --image-pull-policy=Never --restart=Never -- python3 -c "$PROBE"
phase=Pending
for i in $(seq 1 90); do
    phase=$(kubectl -n dta get pod dta-grid-probe -o jsonpath='{.status.phase}' 2>/dev/null || true)
    if [ "$phase" = "Succeeded" ] || [ "$phase" = "Failed" ]; then break; fi
    sleep 3
done
if [ "$phase" = "Succeeded" ]; then
    GRID_OK=1
else
    GRID_OK=0
fi
kubectl -n dta logs dta-grid-probe || true
kubectl -n dta delete pod dta-grid-probe --ignore-not-found

echo "== 5/8 Reader pod"
kubectl -n dta delete pod dta-results-reader --ignore-not-found --wait=true
kubectl apply -f k8s/results-reader.yaml
kubectl -n dta wait --for=condition=Ready pod/dta-results-reader --timeout=180s
if [ $? -ne 0 ]; then
    exit 1
fi

echo "== 6/8 Suites"
TOTAL_START=$(date +%s)
declare -A RESULT SUITE_SECS_BY
RESULT["ui-chrome"]="FAIL"
RESULT["ui-firefox"]="FAIL"
RESULT["api"]="FAIL"

for suite in ui-chrome ui-firefox api; do
    case $suite in
        ui-chrome) JOB=dta-ui-chrome; BROWSER=chrome; ARGS='["-Dgroups=ui", "-Dparallel=methods", "-DthreadCount=2"]' ;;
        ui-firefox) JOB=dta-ui-firefox; BROWSER=firefox; ARGS='["-Dgroups=ui", "-Dparallel=methods", "-DthreadCount=2"]' ;;
        api) JOB=dta-api; BROWSER=chrome; ARGS='["-Dgroups=api"]' ;;
    esac
    if [ "$GRID_OK" -eq 0 ] && { [ "$suite" = "ui-chrome" ] || [ "$suite" = "ui-firefox" ]; }; then
        echo "Grid not ready, skipping $suite"
        continue
    fi
    echo "== 6/$suite Render"
    sed -e "s|__JOB_NAME__|$JOB|g" -e "s|__SUITE__|$suite|g" -e "s|__ARGS__|$ARGS|g" -e "s|__BROWSER__|$BROWSER|g" k8s/tests-job.yaml > /work/results/_render/$JOB.yaml
    echo "== 6/$suite Apply"
    kubectl -n dta delete job "$JOB" --ignore-not-found --wait=true
    kubectl -n dta apply -f /work/results/_render/$JOB.yaml
    if [ $? -ne 0 ]; then
        RESULT[$suite]="FAIL"
        echo "Apply rejected for $suite"
        continue
    fi
    echo "== 6/$suite Wait"
    START=$(date +%s)
    COMPLETE=""
    FAILED=""
    IMAGE_ERROR=""
    IMAGE_ERROR_TIME=0
    while [ "$(kubectl -n dta get job "$JOB" -o jsonpath='{.status.conditions[?(@.type=="Complete")].status}')" != "True" ] && [ "$(kubectl -n dta get job "$JOB" -o jsonpath='{.status.conditions[?(@.type=="Failed")].status}')" != "True" ]; do
        sleep 3
        SUITE_SECS_BY[$suite]=$(( $(date +%s) - START ))
        COMPLETE=$(kubectl -n dta get job "$JOB" -o jsonpath='{.status.conditions[?(@.type=="Complete")].status}')
        FAILED=$(kubectl -n dta get job "$JOB" -o jsonpath='{.status.conditions[?(@.type=="Failed")].status}')
        if [ -z "$FAILED" ]; then
            IMAGE_ERROR=$(kubectl -n dta get pod -l job-name=$JOB -o jsonpath='{.items[0].status.containerStatuses[0].state.waiting.reason}')
            if [ "$IMAGE_ERROR" = "ErrImageNeverPull" ] || [ "$IMAGE_ERROR" = "ImagePullBackOff" ] || [ "$IMAGE_ERROR" = "ErrImagePull" ]; then
                if [ "$IMAGE_ERROR_TIME" -eq 0 ]; then
                    IMAGE_ERROR_TIME=$(date +%s)
                fi
                if [ $(date +%s) -ge $((IMAGE_ERROR_TIME + 90)) ]; then
                    RESULT[$suite]="FAIL"
                    echo "Image not available in the cluster: $IMAGE_ERROR"
                    break
                fi
            else
                IMAGE_ERROR_TIME=0
            fi
        fi
    done
    if [ "$(kubectl -n dta get job "$JOB" -o jsonpath='{.status.conditions[?(@.type=="Complete")].status}' 2>/dev/null || true)" = "True" ]; then
        RESULT[$suite]="PASS"
    fi
    SUITE_SECS_BY[$suite]=$(( $(date +%s) - START ))
    echo "== 6/$suite Copy results"
    mkdir -p /work/results/k8s/$suite
    kubectl -n dta cp dta-results-reader:/data/$suite /work/results/k8s/$suite
    if [ -d /work/results/k8s/$suite/surefire ]; then
        python3 scripts/test-summary.py /work/results/k8s/$suite/surefire
    fi
    echo "== 6/$suite Logs"
    kubectl -n dta logs job/$JOB --tail=80
    if [ "${RESULT[$suite]}" = "FAIL" ]; then
        kubectl -n dta describe pod -l job-name=$JOB
    fi
done

echo "== 7/8 Summary"
echo "Suite Result Seconds"
for suite in ui-chrome ui-firefox api; do
    echo "$suite ${RESULT[$suite]} ${SUITE_SECS_BY[$suite]}"
done
kubectl -n dta get pods -o wide
echo "Total seconds: $(( $(date +%s) - TOTAL_START ))"
kubectl -n dta delete pod dta-results-reader --ignore-not-found

if [ "${RESULT[ui-chrome]}" = "PASS" ] && [ "${RESULT[ui-firefox]}" = "PASS" ] && [ "${RESULT[api]}" = "PASS" ]; then
    exit 0
else
    exit 1
fi
