# Backend image (Java 21, Spring Boot). Build context: apps/backend
#   docker build -f docker/backend/Dockerfile -t sheasy-backend:local apps/backend
# Non-root runtime, healthcheck on /actuator/health/liveness, no secrets baked in:
# all configuration comes from environment variables at runtime.

# Optional warm Maven cache, empty by default. CI replaces this stage with --build-context m2=$HOME/.m2 (CI-06).
FROM scratch AS m2

FROM eclipse-temurin:21-jdk AS build
WORKDIR /src
COPY --from=m2 / /root/.m2/
COPY .mvn/ .mvn/
COPY mvnw pom.xml ./
# Without a warm cache mvnw downloads Maven here: retry once so a network blip does not fail it.
# With one, go-offline is skipped: it would fetch plugins that the build never runs.
RUN chmod +x mvnw \
 && { ./mvnw -B -q --version || { sleep 20; ./mvnw -B -q --version; }; } \
 && { [ -d /root/.m2/repository ] || ./mvnw -B -q dependency:go-offline; }
COPY src/ src/
RUN ./mvnw -B -q -DskipTests package \
 && cp target/*.jar /src/app.jar

FROM eclipse-temurin:21-jre
# curl: HEALTHCHECK and /app/sheasy-support
# Home owned by root (0755), only ~/.ssh (0700) owned by app, for Render SSH (specs/support-tools.md §2.3);
# nothing in the image listens on port 22.
RUN apt-get update \
 && apt-get install -y --no-install-recommends curl \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --system --gid 10001 app \
 && useradd --system --uid 10001 --gid app --no-create-home --home-dir /home/app --shell /usr/sbin/nologin app \
 && install -d -m 0755 -o root -g root /home/app \
 && install -d -m 0700 -o app -g app /home/app/.ssh
WORKDIR /app
COPY --from=build --chown=app:app /src/app.jar /app/app.jar
# Support tools client (specs/support-tools.md §2.5): root-owned, read+execute only. It calls the loopback support port
# 127.0.0.1:${SUPPORT_PORT:-8081}, which is never published (no EXPOSE, not routed by Render).
COPY scripts/sheasy-support /app/sheasy-support
RUN chown root:root /app/sheasy-support && chmod 0555 /app/sheasy-support
USER 10001:10001
# JVM sizing follows the container memory limit; exit (and let the platform restart) on OOM.
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75 -XX:+ExitOnOutOfMemoryError" \
    TZ=UTC \
    SERVER_PORT=8080
EXPOSE 8080
# Liveness, not /actuator/health: a Redis or DB outage must not restart-loop a healthy backend (runbook §3.2).
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD curl -fsS http://127.0.0.1:8080/actuator/health/liveness || exit 1
# Exec form: java is PID 1 and receives SIGTERM for graceful shutdown.
# On Render set PORT=8080 so the platform routes to the same port.
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
