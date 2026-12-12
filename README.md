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
pom.xml
scripts/
  run-tests.ps1
  run-tests.sh
.github/
  workflows/
    docker-tests.yml
src/test/java/com/servet/docker/
  config/
    Settings.java
  api/
    BookingApiTest.java
  ui/
    DriverFactory.java
    SauceDemoLoginTest.java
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

Environment variable takes precedence, then -D system property, then default.

## How the two containers talk

User-defined Docker network `dta-net`. Test container refers to Chrome container by name: `SELENIUM_URL=http://dta-selenium:4444`. Chrome container uses `selenium/standalone-chrome:4.52.0` with `--shm-size=2g`. Its port is published only on 127.0.0.1. Scripts wait until http://localhost:4444/status reports ready.

## Dockerfile decisions

- Pinned base image tag: `maven:3.9.11-eclipse-temurin-21` (no latest).
- pom.xml copied first, then `mvn dependency:go-offline` so dependency layer is cached and only changes when pom.xml changes.
- Sources copied afterwards.
- Runs as non-root user `tester` (uid 1001).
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

## Next

Week 30/31: Docker Compose and Selenium Grid build on this network setup.

## Test targets

- restful-booker by Mark Winteringham (public practice API).
- saucedemo.com by Sauce Labs (public practice UI).

Tests only use these sites as intended.
