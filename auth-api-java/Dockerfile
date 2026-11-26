# Auth API - Java 21 + Spring Boot + SQLite (driver sqlite-jdbc)
# Etapa 1: compilar con Maven
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /build
COPY pom.xml .
RUN mvn -q dependency:go-offline
COPY src ./src
RUN mvn -q package -DskipTests

# Etapa 2: ejecutar solo con el JRE
FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /build/target/auth-api.jar app.jar

ENV DB_PATH=/data/auth.db
RUN mkdir -p /data
VOLUME ["/data"]

EXPOSE 8001
ENTRYPOINT ["java", "-jar", "app.jar"]
