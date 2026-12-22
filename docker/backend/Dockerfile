# Backend image (Java 21, Spring Boot). Build context: apps/backend
#   docker build -f docker/backend/Dockerfile -t sheasy-backend:local apps/backend
# Non-root runtime, healthcheck on /actuator/health/liveness, no secrets baked in:
# all configuration comes from environment variables at runtime.

FROM eclipse-temurin:21-jdk AS build
WORKDIR /src
COPY .mvn/ .mvn/
COPY mvnw pom.xml ./
RUN chmod +x mvnw && ./mvnw -B -q dependency:go-offline
COPY src/ src/
RUN ./mvnw -B -q -DskipTests package \
 && cp target/*.jar /src/app.jar

FROM eclipse-temurin:21-jre
# curl is used only by HEALTHCHECK
RUN apt-get update \
 && apt-get install -y --no-install-recommends curl \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --system --gid 10001 app \
 && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app
WORKDIR /app
COPY --from=build --chown=app:app /src/app.jar /app/app.jar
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
