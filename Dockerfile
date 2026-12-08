# syntax=docker/dockerfile:1
# =====================================================================
# Image SecureTask - build multi-étapes
#  1) "build"   : compile le projet avec Maven (JDK complet)
#  2) "runtime" : image finale minimale (JRE Alpine), sans Maven ni code source
# =====================================================================

# ---------- Étape 1 : compilation ----------
FROM maven:3.10.0-eclipse-temurin-27 AS build
WORKDIR /workspace

# Copie du pom seul d'abord : les dépendances restent en cache tant que le pom ne change pas
COPY pom.xml dependency-check-suppressions.xml ./
RUN mvn -B -q dependency:go-offline

COPY src ./src
# Les tests sont déjà exécutés dans la pipeline CI (job build-test) : on ne les relance pas ici
RUN mvn -B -q package -DskipTests \
    && cp target/securetask-*.jar /workspace/app.jar

# ---------- Étape 2 : image d'exécution ----------
FROM eclipse-temurin:21-jre-alpine AS runtime

LABEL org.opencontainers.image.title="securetask" \
      org.opencontainers.image.description="SecureTask API - projet final DevSecOps"

# Mises à jour de sécurité des paquets Alpine + utilisateur non-root dédié
RUN apk upgrade --no-cache \
    && addgroup -S -g 10001 app \
    && adduser -S -u 10001 -G app -H -s /sbin/nologin app

WORKDIR /app
COPY --from=build --chown=app:app /workspace/app.jar app.jar

# L'application ne tourne jamais en root
USER 10001:10001

# 8080 = API, 8081 = Actuator/metrics (profil prod)
EXPOSE 8080 8081

# Options JVM adaptées aux conteneurs (mémoire limitée par cgroup)
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75 -XX:+ExitOnOutOfMemoryError"

ENTRYPOINT ["java", "-jar", "/app/app.jar"]
