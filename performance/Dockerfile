# Gatling runner: the same pinned Maven base image as the functional tests, with a non-root user
# whose Maven cache folder exists in the image, so the named volume dta-perf-m2 starts owned by uid 1001.
# target/ is created here so Maven can write build output inside the container, not on the bind mount.
ARG BASE_IMAGE=maven:3.10.3-eclipse-temurin-21@sha256:f730a52ec8fe6a7d1de467e7e06f5dc002691ef6c631ef6b7fb166f56b6e1ba2
FROM ${BASE_IMAGE}
RUN useradd --no-log-init -u 1001 -m tester && mkdir -p /home/tester/.m2 && chown -R tester:tester /home/tester/.m2
RUN mkdir -p /app/performance/target && chown -R tester:tester /app
WORKDIR /app
USER 1001:1001
