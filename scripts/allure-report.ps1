param (
    [Parameter(ValueFromRemainingArguments = $true)] [string[]]$Results
)

if ($Results.Count -eq 0) {
    Write-Error "Usage: .\merge-and-report.ps1 <allure-result-folders...>" -ErrorAction Stop
    exit 2
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$mergedFolder = Join-Path $repoRoot "results\allure-merged"
$reportFolder = Join-Path $repoRoot "results\allure-report"
$historyFolder = Join-Path $repoRoot "results\allure-history"
$categoriesPath = Join-Path $repoRoot "src\test\resources\categories.json"



# Step 1: Delete and recreate results/allure-merged and results/allure-report
Remove-Item -Path $mergedFolder -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path $mergedFolder
Remove-Item -Path $reportFolder -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path $reportFolder

# Step 2: Copy entries from each argument folder into results/allure-merged
foreach ($result in $Results) {
    if (-Not (Test-Path -Path $result)) {
        Write-Error "Folder $result does not exist" -ErrorAction Stop
        exit 2
    }
    $entries = Get-ChildItem -Path $result
    foreach ($entry in $entries) {
        if ($entry.Name -eq "environment.properties" -and (Test-Path -Path "$mergedFolder\environment.properties")) {
            continue
        }
        Copy-Item -Path $entry.FullName -Destination $mergedFolder -Recurse -Force
    }
}

# Step 3: Copy categories.json from the repository into results/allure-merged
Copy-Item -Path "$categoriesPath" -Destination $mergedFolder -Force

# Step 4: Copy results/allure-history into results/allure-merged if it exists
if (Test-Path -Path $historyFolder) {
    Copy-Item -Path $historyFolder -Destination (Join-Path $mergedFolder "history") -Recurse -Force
}

# Step 5: Generate the report in the test image docker-test-automation:local
$dockerArgs = @("run", "--rm", "--entrypoint", "mvn", "-v", "dta-m2:/home/tester/.m2", "-v", ("{0}:/app/target/allure-results" -f $mergedFolder), "-v", ("{0}:/app/target/site/allure-maven-plugin" -f $reportFolder), "docker-test-automation:local", "-B", "-Dmaven.repo.local=/home/tester/.m2/repository", "allure:report")
& docker @dockerArgs
if ($LASTEXITCODE -ne 0) {
    Write-Error "Maven command failed with exit code $LASTEXITCODE" -ErrorAction Stop
    exit $LASTEXITCODE
}

# Step 6: Replace results/allure-history with a copy of results/allure-report/history if it exists
if (Test-Path -Path "$reportFolder\history") {
    Remove-Item -Path $historyFolder -Recurse -Force -ErrorAction SilentlyContinue
    Copy-Item -Path "$reportFolder\history" -Destination $historyFolder -Recurse -Force
} else {
    Write-Warning "History folder not found in $reportFolder"
}

# Step 7: Print the report location
Write-Output "Report location: $reportFolder\index.html"
exit 0
