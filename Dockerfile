# Use pinned Maven with JDK 21
FROM maven:3.9.11-eclipse-temurin-21

# Set working directory
WORKDIR /app

# Create non-root user
RUN useradd -u 1001 -m tester && chown -R tester:tester /app

# Copy POM and download dependencies
COPY --chown=tester:tester pom.xml .
USER tester
RUN mvn -B -q dependency:go-offline -Dmaven.repo.local=/home/tester/.m2/repository

# Copy source code
COPY --chown=tester:tester src ./src

# Pre-create the report folder as tester so a mounted reports volume does not make target/ root-owned
RUN mkdir -p target/surefire-reports

# Set Maven options
ENV MAVEN_OPTS=""

# Run tests with custom Maven repository location
ENTRYPOINT ["mvn", "-B", "-Dmaven.repo.local=/home/tester/.m2/repository", "test"]

# Default to API tests
CMD ["-Dgroups=api"]
