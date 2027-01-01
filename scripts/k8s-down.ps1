$ErrorActionPreference = 'Stop'

# Check if docker info works
docker info

# Inspect the toolbox image
docker image inspect dta-toolbox:local > $null 2>&1
if ($LASTEXITCODE -ne 0) {
    throw "build the toolbox first with scripts/run-k8s.ps1"
}

# Run the k8s-down script using the toolbox image
docker run --rm -v //var/run/docker.sock:/var/run/docker.sock dta-toolbox:local kind delete cluster --name dta

# Check if the command was successful
if ($LASTEXITCODE -ne 0) {
    throw "kind delete cluster failed"
}

# Print result
Write-Output "results/k8s kept"
