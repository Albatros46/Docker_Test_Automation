# Docker Test Automation

[![docker-tests](https://github.com/Albatros46/Docker_Test_Automation/actions/workflows/docker-tests.yml/badge.svg)](https://github.com/Albatros46/Docker_Test_Automation/actions/workflows/docker-tests.yml)

Week 29 of a 52-week QA automation roadmap. First week of the DevOps phase: Docker basics for test automation. The same Java tests run the same way on any machine and in CI because they run inside a container.

## What it shows

- Java 21, Maven, TestNG, REST Assured, Selenium tests packaged in a Docker image.
- Two containers: test container talks to Chrome container over a user-defined Docker network.
- API tests against restful-booker (ping, create and read booking).
- UI tests against saucedemo.com (standard user login, locked out user error).
- Configuration by environment variables.
- GitHub Actions workflow runs the tests on pushes to main and on pull requests (Markdown-only changes are skipped).

## Project layout

```
Dockerfile
.dockerignore
.trivyignore.yaml
compose.yaml
compose.ci.yaml
pom.xml
performance/
  Dockerfile
  pom.xml
  src/test/java/com/servet/perf/
    PerfConfig.java
    BookingFlow.java
    SmokeSimulation.java
    LoadSimulation.java
    SpikeSimulation.java
security/
  zap/
    baseline.yaml
    full.yaml
    rules.tsv
scripts/
  allure-report.ps1
  allure-report.sh
  perf-summary.py
  run-grid.ps1
  run-grid.sh
  run-perf.ps1
  run-perf.sh
  run-tests.ps1
  run-tests.sh
  scan-image.ps1
  scan-image.sh
  test-summary.py
  run-security.ps1
  run-security.sh
  zap-gate.py
  zap-summary.py
  run-k8s.ps1
  run-k8s.sh
  k8s-down.ps1
  k8s-down.sh
k8s/
  toolbox.Dockerfile
  kind-config.yaml
  namespace.yaml
  grid-values.yaml
  data-pvc.yaml
  results-reader.yaml
  tests-job.yaml
.github/
  dependabot.yml
  workflows/
    docker-tests.yml
    grid-run.yml
src/test/java/com/servet/docker/
  config/
    Settings.java
  api/
    BookingApiTest.java
  ui/
    DriverFactory.java
    SauceDemoLoginTest.java
  flaky/
    FlakyDemoTest.java
  report/
    AllureRunListener.java
    AllureUiListener.java
    RetryOnceAnalyzer.java
    RetryRegistrationListener.java
src/test/resources/
  allure.properties
  categories.json
```

## Run it

**Windows:**

```powershell
scripts/run-tests.ps1 -Suite all|api|ui
```

**Linux / macOS / CI:**

```bash
bash scripts/run-tests.sh all|api|ui
```

The script builds the image, creates the network, starts Chrome for ui/all, runs each suite with its own reports folder (results/api, results/ui), removes the Chrome container and network, and exits 1 if any suite failed.

**Manual commands:**

Build the image:

```bash
docker build -t docker-test-automation:local .
```

Run API tests:

```bash
docker run --rm docker-test-automation:local -Dgroups=api
```

## Configuration

| Variable | Default | Description |
|----------|---------|-------------|
| API_BASE_URL | https://restful-booker.herokuapp.com | Base URL for API tests |
| UI_BASE_URL | https://www.saucedemo.com | Base URL for UI tests |
| SELENIUM_URL | (empty) | Remote WebDriver URL; empty means local ChromeDriver |
| HEADLESS | true | Run Chrome headless |
| BROWSER | chrome | Browser for the UI tests: chrome or firefox; anything else fails with "Unsupported BROWSER" |

Environment variable takes precedence, then -D system property, then default.

## How the two containers talk

User-defined Docker network `dta-net`. Test container refers to Chrome container by name: `SELENIUM_URL=http://dta-selenium:4444`. Chrome container uses `selenium/standalone-chrome:4.52.0` (pinned by digest) with `--shm-size=2g`. Its port is published only on 127.0.0.1. Scripts wait until http://localhost:4444/status reports ready.

## Dockerfile decisions

- Pinned base image: `maven:3.10.3-eclipse-temurin-21` by tag and digest (no latest).
- Since week 30 no dependencies are downloaded into the image; Maven resolves them at run time into the volume `dta-m2` (see Image quality).
- Sources copied afterwards.
- Runs as non-root user `tester`, set as numeric `USER 1001:1001`.
- .dockerignore keeps target, .git and IDE files out of the build context.
- target/surefire-reports pre-created as tester so a mounted reports folder does not make target root-owned.

## Results

Measured locally (Windows 11, Docker Desktop 29.10.1):

- API tests: 2/2 green.
- UI tests: 2/2 green.
- Whole script: 45 s and 115 s in two runs (the longer run recompiled changed sources); both include the image build.
- Image size: approximately 1 GB.

Control run: API_BASE_URL pointing to a non-existent path caused both API tests to fail (expected 201/200) and the container exited with code 1.

CI results are shown by the badge above.

## Lessons

1. Mounting a reports folder into target/ made Docker create target/ as root, so the non-root user could not compile. Fixed by pre-creating the folder in the image.
2. REST Assured cannot serialize a Map body without a JSON library. Jackson added.
3. An empty environment variable must fall back to the default, otherwise HEADLESS="" became false.

## Image quality (week 30)

### Pinning
Base images are pinned by tag AND digest, ensuring that a moved tag does not change what is built. Dependabot proposes updates weekly for Docker, Maven, and GitHub Actions. OCI labels title, description, source, url, version, revision (git commit) and created (UTC) are set; url and version override misleading values inherited from the base image.

### Lint and scan
The `scripts/scan-image.sh` and `scripts/scan-image.ps1` scripts perform the following:
1. Lint the Dockerfile with hadolint.
2. Build the image with the revision and created labels.
3. Scan the image for fixable HIGH and CRITICAL vulnerabilities using Trivy (timeout 15 minutes).

Exit code 0 = clean, 1 = vulnerabilities found, 2 = Trivy did not produce a report (a scan error, not a finding). CI runs the same script in the job `image-quality` and uploads the report as `scan-report`.

hadolint failed the first run with DL3066 (USER with a name instead of a numeric uid); now `USER 1001:1001`.

### What the first scan found
The first Trivy scan of the week-29 image found 52 findings, including 21 HIGH in Ubuntu packages and 30 HIGH and 1 CRITICAL in Java libraries. 29 of the 31 Java findings came from Maven plugin libraries that `dependency:go-offline` had put into the image (for example maven-core 3.2.5, jetty 9.4, jsoup 1.10.2), 2 from Maven's own libraries; none came from the test dependencies.

### Fixes and trade-offs
- Base image upgraded to Maven 3.10.3 with Ubuntu 26.04, pinned by digest.
- apt-get upgrade during the build applies Ubuntu security fixes released after the base image.
- /usr/bin/pebble is removed. It is a Go service manager that the Ubuntu 26.04 base layer ships outside any apt package, so apt cannot update it; it had 6 HIGH findings in its Go standard library and the tests never use it.
- No dependency download into the image: Maven resolves dependencies at run time into the named volume dta-m2 (about 61 MB, owned by uid 1001).
- Result: 0 fixable HIGH or CRITICAL findings (from 52).
- Trade-off: with an empty cache volume the first test run takes 144 s, the next runs 35 s.
- The image did not get smaller: 1.01 GB in week 29, 1.09 GB now, because the upgraded Ubuntu packages are an extra layer.

### Accepted risk
- None at the moment. .trivyignore.yaml holds an empty list.
- On the way there, with Maven 3.9.16, one finding was left (CVE-2026-102554 in guava 33.6.0 inside Maven itself). It was accepted with a reason and an expiry date.
- Minutes after Dependabot was added it opened a pull request for Maven 3.10. I had only searched the 3.9 tags. Maven 3.10.3 ships guava 33.8.0 without that finding, so the base image was upgraded and the entry was removed.
- The file stays so that any future accepted finding is a reviewed change with a reason and an expiry date; an expired entry fails the scan again.

### Control runs

hadolint failed on DL3066; Trivy exited 1 on the unfixed image; with a wrong API_BASE_URL both API tests fail and the container exits 1.

## Grid and Compose (week 31)

The Compose file `compose.yaml` starts `selenium-hub` (Selenium Grid hub 4.52.0), `chrome` and `firefox` (node images 4.52.0). The tests run in a separate `tests` container that talks to the hub on the Docker network. Only the hub port is published, on 127.0.0.1:4444; the nodes and the tests publish no ports. Every external image is pinned by digest; the tests image is built from the pinned Dockerfile base. The Maven cache is still the named volume `dta-m2` and `docker compose down` never removes it (no `-v`).

| Service | Image | Published port | Role |
|---------|-------|----------------|------|
| selenium-hub | selenium/hub:4.52.0 (pinned by digest) | 127.0.0.1:4444 | Grid hub |
| chrome | selenium/node-chrome:4.52.0 (pinned by digest) | none | Chrome node, 2 sessions |
| firefox | selenium/node-firefox:4.52.0 (pinned by digest) | none | Firefox node, 2 sessions |
| tests | built from the Dockerfile | none | Runs the Maven tests with `SELENIUM_URL=http://selenium-hub:4444` |

How to run:
- On Windows: `scripts/run-grid.ps1`
- On Linux, macOS, and CI: `bash scripts/run-grid.sh`

The script deletes old results, builds the tests image, starts the Grid, waits up to 90 seconds until Chrome and Firefox have a slot, runs the UI suite on Chrome, the UI suite on Firefox (both with `-Dparallel=methods -DthreadCount=2`), and the API suite once. Then, it runs `docker compose down`. Results go to `results/chrome`, `results/firefox`, and `results/api`. The exit code is 1 if any suite fails.

Measured in this run:
- The bash script run took 121 seconds in total (UI Chrome 22 seconds, UI Firefox 28 seconds, API 19 seconds), exit 0, 2 of 2 tests green in each suite.
- The PowerShell script run took 89 seconds in total (UI Chrome 17 seconds, UI Firefox 22 seconds, API 19 seconds), exit 0.
- Chrome UI suite with the Grid already up, one run each: `-DthreadCount=1` took 21 seconds, `-DthreadCount=2` took 14 seconds, both 2 of 2 green. These are single runs that include container start-up, so they show only a small difference, not a reliable speed-up.

### Control runs
- **BROWSER=edge:** The test run stops with "Unsupported BROWSER: edge, use chrome or firefox" and exits 1.
- **Firefox node stopped:** The Firefox UI run fails after 73 seconds with a `SessionNotCreatedException` (session request timeout 60 seconds) and exits 1.
- **USER tester in a scratch copy of the Dockerfile:** The lint step prints "[1/3] FAIL lint" (hadolint DL3066) and the script exits 1.

### What Grid does not solve
- The Grid does not make a single test faster (the measured difference above is small and single-run).
- It does not replace the standalone scripts (scripts/run-tests.*), which stay unchanged.
- The test data and the live sites saucedemo.com and restful-booker are still outside our control, so a site outage fails the run the same way as before.

## CI in depth (week 32)

The workflow `docker-tests.yml` runs four kinds of jobs. The Grid job is a matrix that calls the reusable workflow `grid-run.yml` once for each browser and JDK.

```mermaid
flowchart LR
  trigger[push, pull request, schedule, manual] --> lint[lint-workflows: actionlint]
  trigger --> tests[tests: API and UI on the default image]
  trigger --> iq[image-quality: hadolint and Trivy]
  trigger --> grid[grid matrix: browser x JDK]
  grid --> c21[chrome, JDK 21: UI and API]
  grid --> f21[firefox, JDK 21: UI]
  grid --> c25[chrome, JDK 25: UI]
  grid --> f25[firefox, JDK 25: UI]
```

Caches:

| Cache | Stored in | Key | Used by |
|-------|-----------|-----|---------|
| Maven repository | `.m2-ci/`, mounted as `/home/tester/.m2` | `maven-<runner.os>-jdk<jdk>-<hash of pom.xml>` | Grid legs |
| Docker layers | GitHub Actions cache (BuildKit) | scope `jdk<jdk>` | Grid legs |

The tests job does not use these caches. A cache hit has not been measured yet; the first CI run after v1.3.0 will show it.

Job summary: `scripts/test-summary.py` reads the JUnit XML files and writes one row per suite, the failed tests, and an error annotation for each failure. Example from the default local run (`bash scripts/run-grid.sh`, suites api, chrome and firefox, times in seconds):

| Suite | Tests | Passed | Failed | Errors | Skipped | Time (s) |
| --- | --- | --- | --- | --- | --- | --- |
| api | 2 | 2 | 0 | 0 | 0 | 5.0 |
| chrome | 2 | 2 | 0 | 0 | 0 | 5.8 |
| firefox | 2 | 2 | 0 | 0 | 0 | 19.8 |

Schedule and control run:
- `schedule` runs every Monday at 03:17 UTC against the public practice sites.
- `workflow_dispatch` with `break_api` set to true points the API tests at a path that does not exist. The expected result is 2 failures in the job summary, each with an error annotation. The local control run gave exactly that. The CI control run is still pending.

What the matrix does not prove:
- Only Chrome and Firefox. Edge and Safari are not tested.
- The JDK 25 legs run the UI suite only; the API suite runs on JDK 21. The JDK 25 image was built locally and its API suite passed there, but not yet in CI.
- The tests use the live public sites. A green run shows that they worked at that time, not that they are stable.
- CI, first run after the push (cold caches): 7 of 7 jobs green in 2 min 43 s; Grid legs 120-153 s.
- CI control run with `break_api=true` (warm caches): the `tests` job is red with two annotations (`expected: 201`, `expected: 200`), all other jobs green, 1 min 49 s; Grid legs 84-99 s. The warm caches saved about a third of the Grid time.

Measured locally in this session (Docker Desktop, images already built):
- Default run: ui-chrome 29 s, ui-firefox 42 s, api 19 s, exit 0.
- `BROWSERS=firefox RUN_API=0`: only ui-firefox ran (30 s), exit 0.
- `BROWSERS=edge`: "ERROR: unknown browser 'edge' in BROWSERS (allowed: chrome firefox)", exit 2.
- actionlint on a copy with an unknown key: exit 1.

## Test reporting (week 33)

### What a report contains

- Allure 2 with TestNG and the REST Assured filter; the AspectJ agent records the steps.
- Every API test attaches the request and the response.
- Every failed UI test attaches a screenshot and the page source.
- Every result has the parameters `browser` (chrome, firefox, or none for API) and `jdk` (21 or 25).
- `environment.properties` records the base image, the Selenium Grid version and the commit. The merged report keeps the file of the first leg (chrome, JDK 21).

### Categories

`src/test/resources/categories.json` is checked in this order:

- **Infrastructure**: failed, broken or skipped with a message such as `TimeoutException`, `SessionNotCreatedException`, `Connection refused` or `Failed to create WebDriver`.
- **Product defects**: any other failed assertion.
- **Test defects**: any other broken test, that is an exception in test code.

### Flaky tests

- In CI the Grid legs set `RETRY_FAILED=1`: a failed UI test runs once more.
- If the second attempt passes, the test counts as flaky: green, but listed in the "Flaky tests" table of the job summary. In Allure the first attempt is shown in the Retries tab of the test.
- Locally `RETRY_FAILED` defaults to 0, so nothing is retried.
- `FlakyDemoTest` fails on its first attempt and passes on its second, on purpose. It runs only when the manual input `flaky_demo` is true, on the chrome JDK 21 leg. Without retries it is red.
- A retry is not a fix. It only shows which tests are unstable, so they can be fixed.

### Build the report locally

After a Grid run:

- Windows: `scripts/allure-report.ps1 results/allure-chrome results/allure-firefox results/allure-api`
- Linux/macOS: `bash scripts/allure-report.sh results/allure-chrome results/allure-firefox results/allure-api`

The script merges the folders into `results/allure-merged`, adds `categories.json` and the history from `results/allure-history`, generates the report with allure-maven inside the test image and writes it to `results/allure-report`. The new history is kept in `results/allure-history`. Open `results/allure-report/index.html`.

### History and GitHub Pages

The job `report` runs after the Grid matrix, on pushes to main and on manual runs. It downloads all `allure-results-*` artifacts, restores the history from an Actions cache, builds the report and publishes it to GitHub Pages. Only this job has the permissions `pages: write` and `id-token: write`.

Report: https://albatros46.github.io/Docker_Test_Automation/

First CI runs with the report: 8 of 8 jobs green in 3 min 7 s, the report job took 76 s. The manual run with `flaky_demo` was green in 3 min 21 s, with FlakyDemoTest passing on its second attempt; the trend then showed two runs.

### Trade-offs

- The history lives in an Actions cache, not in the repository. It is lost when the cache is unused for 7 days; the trend then starts again.
- The report is only built on main and on manual runs, so pull requests do not overwrite the public page.
- The report is public. It contains only test data of the public practice sites, no secrets.

## Performance testing (week 34)

### Why a local target
The performance tests are run against a LOCAL restful-booker container running on the Compose network. The public restful-booker API is not load tested. Gatling is chosen because the roadmap is Java: the simulations are plain Java with the same Maven and JDK toolchain. k6 would add JavaScript and a second runtime. The scripts refuse any base URL that is not localhost, 127.0.0.1, booker or booker-debug (exit code 2), unless PERF_ALLOW_REMOTE=1 is set; no script or workflow sets it.

### The flow and the profiles
The flow for each virtual user: POST /auth (token), GET /booking, GET /booking/{id}, POST /booking with a CSV feeder of 10 invented bookings, and PUT /booking/{id} with the token cookie. Each check reads the response body, not only the status. The profiles are:
- **smoke**: 1 user, 1 iteration, runs in CI on every push to main.
- **load**: Ramp to 20 users over 60 seconds, then hold at 20 users for 120 seconds, runs weekly in CI.
- **spike**: 5 users for 30 s, then 50 users at once for 60 s, then back to 5 users for 30 s; manual only.

All profiles use Gatling's closed model: the number of concurrent users is fixed, and each user starts its next iteration as soon as the last one ends, without think time. The requests per second below are therefore the maximum this target delivers, not a realistic user load.

### Thresholds
The performance thresholds are:
- Error rate below 1%
- p95 below 500 ms
- p99 below 1000 ms
For the smoke run, an additional requirement is:
- 100% successful requests

These thresholds are starting values measured on this machine, not an SLA. They were not changed: the slower load run (p95 204 ms, p99 278 ms) is below 500 ms and 1000 ms.

### Run it
To run the performance tests locally, use the following command:
- For Linux/macOS/Git Bash: `PERF_PROFILE=smoke|load|spike scripts/run-perf.sh`
- For Windows PowerShell: `$env:PERF_PROFILE = 'load'; scripts/run-perf.ps1` (default `smoke`)

The `scripts/run-perf.sh` script starts the target and Gatling services through a Compose profile named `perf`. The script always stops the stack without removing volumes. The target has 1.0 CPU, 512 MB of memory and a healthcheck on /ping. For local debugging only, the service `booker-debug` on the profile `perf-debug` publishes 127.0.0.1:3001.

### Measured numbers
| Run         | Requests | Requests/s | p50 ms | p95 ms | p99 ms | Mean ms | Max ms |
|-------------|----------|------------|--------|--------|--------|---------|--------|
| Load run 1  | 66,370   | 372.9      | 18     | 204    | 278    | 44      | 599    |
| Load run 2  | 89,185   | 501.0      | 12     | 148    | 227    | 32      | 370    |
| Difference  | +34%     | +34%       | -33%   | -27%   | -18%   | -27%    | -38%   |
| Spike       | 73,875   | 610.5      | 8      | 342    | 488    | 44      | 851    |
| Smoke       | 5        | -          | -      | 46     | 46     | -       | -      |

Load run 2 is 34 % higher in requests/s and lower in every latency figure than load run 1, although both runs use the same profile on the same machine.

### Control run
The control run sets `PERF_BREAK=1`, which sets the p95 threshold to 1 ms. The smoke run then fails with `[KO] all requests: p95 response time < 1 ms (actual 46 ms)` and exit code 1; the other three assertions pass.

### CI
- Push to main runs smoke.
- The weekly schedule runs load.
- Manual runs take the inputs `perf_profile` (smoke, load, spike) and `perf_break` (control run, p95 threshold 1 ms, the job must fail). The job uploads the Gatling report as artifact `gatling-<profile>` and writes the table and assertions into the job summary with `scripts/perf-summary.py`.
- Gatling 3.17 writes no `stats.json`, so the summary reads the statistics table of the report's `index.html`.
- CI, first runs after v1.5.0: push run 9 of 9 jobs green in 3 min 20 s (performance job, smoke, 58 s). Manual `perf_profile=load`: 130,925 requests, 0 % errors, p95 106 ms, p99 183 ms on the GitHub runner (faster than the local machine - another reason not to compare absolute numbers across machines). Manual `perf_break=true`: only the performance job red with `[KO] all requests: p95 response time < 1 ms (actual 12 ms)`.

### Trade-offs
The shared CI runners can provide noisy results due to differences in performance between runs. CI checks the smoke run for correctness and the weekly load run for trends, rather than absolute speed. The target has limited resources (1 CPU, 512 MB), so the numbers describe this setup and not production. The report module `gatling-charts-highcharts` is under its own licence (free use as delivered, no modification or re-use of its code, including the Highcharts JavaScript). The project uses it unmodified; the HTML report is kept only as a 14-day CI artifact and is not committed or published to Pages. Gatling 3.17 prints a deprecation warning for assertions; they still work and are used in this version.

## Security testing (week 35)

Only a local target is scanned. Scanning a host you do not own is not acceptable and can be illegal, so the scripts refuse any other host with exit 2, and no other site is scanned. The target is a local OWASP Juice Shop container, image `bkimminich/juice-shop:20.5.0` pinned by digest, on Compose profile `security`, with 1.0 CPU, 1 GB memory, a healthcheck and no host port. The debug service `juice-shop-debug` on profile `security-debug` publishes `127.0.0.1:3000`. Juice Shop is an intentionally vulnerable training app under the MIT licence, according to the image label.

### What runs

- DAST uses OWASP ZAP 2.17.1 (`zaproxy/zap-stable`, pinned by digest) with the Automation Framework plans `security/zap/baseline.yaml` and `security/zap/full.yaml`.
- **baseline:** spider for up to 2 minutes, passive scan for up to 3 minutes, and traditional HTML and JSON reports.
- **full:** the same checks plus an active scan limited to 10 minutes total and 2 minutes per rule.
- `scripts/run-security.sh` and `scripts/run-security.ps1` run the scans with `ZAP_PROFILE` set to `baseline` or `full` and `ZAP_BREAK` set to `0` or `1`. `scripts/zap-gate.py` applies the gate, and `scripts/zap-summary.py` writes the Markdown table for the job summary.

### Gate

`security/zap/rules.tsv` decides the result. By default, High alerts FAIL, while Medium, Low and Informational alerts WARN. A rule can instead say IGNORE, WARN or FAIL; IGNORE requires a one-line reason. The job is red when at least one FAIL is found.

Juice Shop is intentionally vulnerable, so its alerts are WARN rather than IGNORE, and the baseline is green with warnings. The gate is about NEW High alerts in a real application.

Control run: `ZAP_BREAK=1` switches alert 10038 to FAIL. The measured result was gate FAIL with exit 1 in both the bash and PowerShell scripts.

### Trivy repo scan

Trivy 0.77.0, using an image pinned by digest, runs `fs --scanners vuln,secret --severity HIGH,CRITICAL --ignore-unfixed`. It scanned `pom.xml` and `performance/pom.xml` and found 0 vulnerabilities in the repo.

The controls used a scratch copy and were not committed. A fake AWS-format access key was found as CRITICAL under the AWS rule. A `pom.xml` with `log4j-core` 2.14.1 gave CVE-2021-44228 (CRITICAL), CVE-2021-45046 (CRITICAL) and CVE-2021-45105 (HIGH). Both controls exited 1.

### Measured results

- Baseline spider: 19 seconds and 133 URLs found.
- Full active scan: 2 minutes 15 seconds, with no alerts beyond the passive ones.
- Run times including container start: baseline 99 s and 86 s; full 291 s.
- Every run had 3 alerts in total: baseline twice, full once and the control run.
  - Medium: 10038 Content Security Policy (CSP) Header Not Set.
  - Medium: 10098 Cross-Domain Misconfiguration.
  - Informational: 10109 Modern Web Application.
- There were no High and no Low alerts.
- The only host contacted in the reports was `juice-shop:3000`.

### Trade-offs

DAST finds runtime problems only on pages the spider reaches, and an unauthenticated scan does not see logged-in pages. Juice Shop is a single-page app: the classic spider mostly sees the HTML shell, scripts and static files, which is why the active scan found nothing beyond the passive alerts. Real coverage would need the browser-based AJAX spider and an authenticated context; both are left out this week to keep the scan short and are named here so the green result is not over-read. Passive checks are safe to run on every push; active checks send attack payloads, so they run only against a local target and only manually. False positives go into `rules.tsv` with a reason. Scan time is bounded by the plan limits: 2 minutes for the spider, 3 minutes for passive scanning and 10 minutes for active scanning.

### CI

The `security` job in `.github/workflows/docker-tests.yml` runs on push to main, on the weekly schedule (always baseline) and on manual runs with the `zap_profile` and `zap_break` inputs. The artifact is `zap-<profile>`, containing HTML and JSON reports for 14 days.

CI, first runs after v1.6.0: push run 10 of 10 jobs green in 3 min 25 s, security job 92 s. Manual `zap_profile=full`: green, security job 230 s (spider 133 URLs in 18 s, active scan 1 min 16 s, the same 3 alerts). Manual `zap_break=true`: only the security job red with `FAIL Content Security Policy (CSP) Header Not Set 10038`.

## Kubernetes (week 39)

### Overview
This section outlines the configuration and operation of a Java/Selenium test project using Kubernetes. The project uses a local kind cluster, a Helm release, Kubernetes Jobs, and a PersistentVolumeClaim (PVC) for results storage. A toolbox container is used to run `kubectl`, `helm`, and `kind` on a Windows machine due to restricted policies.

### Kubernetes Cluster
- **Cluster**: `dta` (one control-plane node)
- **Namespace**: `dta` with Pod Security label `pod-security.kubernetes.io/enforce: baseline`, ResourceQuota, and LimitRange.
- **Resource Management**: Uses a PersistentVolumeClaim for persistent storage and a ClusterIP Service for the Selenium Grid hub.

### Test Execution
- **Jobs**: Three Jobs (`ui-chrome`, `ui-firefox`, `api`) each run a different suite of tests.
- **Job Configuration**: Jobs are used instead of Deployments because each test run has an end (`backoffLimit: 0`, `activeDeadlineSeconds: 1200`, `ttlSecondsAfterFinished: 86400`).
- **Security Settings**: Each Job runs as non-root with specific user and group IDs, no privilege escalation, and all capabilities dropped.

### Results Management
- **PersistentVolumeClaim (PVC)**: Used to store test results and Maven cache across runs.

### Why a PVC and not hostPath
The first plan mounted the results and the Maven cache from the node with hostPath. The namespace `dta` enforces Pod Security `baseline`, and `baseline` forbids hostPath volumes, so the Jobs would not run. A server-side dry run with hostPath produced a PodSecurity warning. The decision: one PersistentVolumeClaim `dta-data` (RWO, 5 Gi). The subPath `m2` holds the Maven cache, and one folder per suite holds the Surefire and Allure results. The results leave the cluster with the reader pod `dta-results-reader`, which mounts the same PVC, and `kubectl cp`. The Pod Security label stays `baseline`; it was not relaxed.

### Why a toolbox container
On the owner's Windows machine the Windows Application Control policy blocks `kubectl.exe` and `helm.exe` in `E:\tools\k8s`. The policy is not changed or worked around. Instead `kind`, `kubectl` and `helm` run as Linux binaries in `k8s/toolbox.Dockerfile`: a digest-pinned Debian base, the Docker CLI copied from a digest-pinned docker image, and each binary downloaded at build time and checked with `sha256sum -c` (the build fails on a mismatch). Versions: kind v0.33.0, kubectl v1.37.4, Helm v4.3.3. The toolbox runs as root because the Docker socket is root-owned on Docker Desktop; that is root-equivalent on the host Docker and is for local use only. The Windows binaries in `E:\tools\k8s` are not used any more and were not deleted.

### Scripts
- `scripts/run-k8s.ps1` and `scripts/run-k8s.sh`: create the cluster if missing, build and load the test image and the toolbox image into kind, install the Grid chart (checksum-checked download, `helm upgrade --install --wait`), wait for the Grid with a probe pod, run the three Jobs, copy the results and print a summary. The exit code is non-zero if a suite fails.
- `scripts/k8s-down.ps1` and `scripts/k8s-down.sh`: delete the cluster; the results folder stays.

### Measured numbers and control runs
- Cold start, cluster deleted first: 483 s in total. Cluster ready after about 17 s. Loading the test image into kind about 50 s, loading the toolbox image about 56 s. Helm install 179 s (image pulls). Grid probe 4 s. The three suites one after another 169 s: ui-chrome 58 s, ui-firefox 61 s, api 42 s.
- Warm run, cluster and images present: 268 s in total. Loading the toolbox image 43 s, Helm 3 s, probe 3 s, suites 157 s (chrome about 50 s, firefox about 62 s, api about 45 s).
- Test counts: ui-chrome 2 tests, ui-firefox 2 tests, api 2 tests, 0 failures, 0 errors. The same counts as `scripts/run-grid.ps1`.
- Control (a): the Firefox node pod was deleted during its Job; Kubernetes started a new Firefox pod and the Job still completed, 2 of 2 tests passing, 63 s.
- Control (b): a wrong image tag leaves the pod in `ErrImageNeverPull`; the script marks the suite FAIL after 90 s.
- Control (c): Firefox scaled to 0; the Firefox Job failed after about 4 minutes with test failures and the script exits non-zero. Firefox was scaled back to 1 afterwards.

### Trade-offs
- Limited to One Node: kind is not suitable for production Kubernetes.
- No Autoscaling: KEDA (Kubernetes Event-Driven Autoscaling) is the next step.
- Increased Complexity: More moving parts compared to Docker Compose.
- Toolbox image load: about 40 s on a warm run. The probe only needs Python, so a later version can use the test image when it is already on the node and skip this load.
- Cold Start Dependency: Cold runs depend on internet image pulls.
- VNC is switched off on both browser nodes (`SE_START_VNC=false`, `SE_START_NO_VNC=false` in `k8s/grid-values.yaml`): the tests do not need it, so the chart's default VNC password (`SE_VNC_PASSWORD` in the chart Secret) has no listener. Whoever turns VNC on for debugging must set a real password first.

### How to Run
- **Windows**: `powershell -ExecutionPolicy Bypass -File scripts/run-k8s.ps1`
- **Linux and CI**: `scripts/run-k8s.sh` runs inside the toolbox image, as the `kubernetes` job does. It needs the repo at `/work`, the Docker socket and the network `kind`:
```
docker build -f k8s/toolbox.Dockerfile -t dta-toolbox:local k8s
docker network create kind
docker run --rm --network kind -v /var/run/docker.sock:/var/run/docker.sock -v "$PWD:/work" -e HOST_REPO_PATH="$PWD" -w /work dta-toolbox:local bash scripts/run-k8s.sh
```

### Clean Up
- `powershell -ExecutionPolicy Bypass -File scripts/k8s-down.ps1`

### CI
CI, first run after v1.7.0: 11 of 11 jobs green; the `kubernetes` job took 311 s on a fresh runner (cluster, Grid install and the three Jobs), the suites themselves 76 s (ui-chrome 26 s, ui-firefox 26 s, api 23 s), 2 tests each, as in the compose Grid.

## Next
Week 40: SonarQube, JaCoCo and one quality gate.


## Test targets

- restful-booker by Mark Winteringham (public practice API). The performance tests use its Docker image `mwinteringham/restfulbooker` locally, never the public instance.
- saucedemo.com by Sauce Labs (public practice UI).
- OWASP Juice Shop (intentionally vulnerable training app). The security tests use its Docker image `bkimminich/juice-shop` on the local Compose network only, never a public instance.

Tests only use these sites as intended.
