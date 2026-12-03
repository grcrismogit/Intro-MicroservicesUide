# Auth API - Java 21 + Spring Boot + SQLite (local) o DynamoDB (AWS) según DB_ENGINE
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

ENV DB_ENGINE=sqlite \
    DB_PATH=/data/auth.db
RUN mkdir -p /data
VOLUME ["/data"]

EXPOSE 8001
# MaxRAMPercentage: la JVM se ajusta a la memoria de la tarea Fargate
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "app.jar"]
