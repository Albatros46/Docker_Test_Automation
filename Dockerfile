ARG BASE_IMAGE=maven:3.10.3-eclipse-temurin-21@sha256:f730a52ec8fe6a7d1de467e7e06f5dc002691ef6c631ef6b7fb166f56b6e1ba2
ARG REVISION=unknown
ARG CREATED=unknown
FROM ${BASE_IMAGE}
ARG REVISION
ARG CREATED
LABEL org.opencontainers.image.title="docker-test-automation" \
      org.opencontainers.image.description="Java API and UI tests that run in a container" \
      org.opencontainers.image.source="https://github.com/Albatros46/Docker_Test_Automation" \
      org.opencontainers.image.url="https://github.com/Albatros46/Docker_Test_Automation" \
      org.opencontainers.image.version="1.4.0" \
      org.opencontainers.image.revision=$REVISION \
      org.opencontainers.image.created=$CREATED
# Apply OS security fixes
RUN apt-get update && apt-get upgrade -y --no-install-recommends && rm -rf /var/lib/apt/lists/*
# Remove pebble: an unpackaged Go service manager from the Ubuntu 26.04 base layer that apt cannot update and the tests never use
RUN rm -f /usr/bin/pebble
# Set working directory
WORKDIR /app
# Create non-root user and Maven cache folder
RUN useradd --no-log-init -u 1001 -m tester && mkdir -p /home/tester/.m2 && chown -R tester:tester /app /home/tester/.m2
# a numeric uid:gid lets the host check the user is not root
USER 1001:1001
# Dependencies are resolved at run time into a cache volume, so Maven plugins and their libraries are not shipped in the image
COPY --chown=tester:tester pom.xml .
# Copy source code
COPY --chown=tester:tester src ./src
# Pre-create the report folders as tester so a mounted reports volume does not make target/ root-owned
RUN mkdir -p target/surefire-reports target/allure-results target/site
# Set Maven options
ENV MAVEN_OPTS=""
# Run tests with custom Maven repository location
ENTRYPOINT ["mvn", "-B", "-Dmaven.repo.local=/home/tester/.m2/repository", "test"]
# Default to API tests
CMD ["-Dgroups=api"]
