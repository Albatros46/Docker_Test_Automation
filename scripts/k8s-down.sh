#!/usr/bin/env bash
set -euo pipefail

KIND_CLUSTER=${KIND_CLUSTER:-dta}

if command -v kind &> /dev/null
then
    kind delete cluster --name "$KIND_CLUSTER"
    echo "cluster $KIND_CLUSTER deleted"
    kind get clusters
else
    echo "kind not found"
    exit 1
fi
