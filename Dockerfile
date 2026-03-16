FROM maven:3.9.9-eclipse-temurin-21 AS build
WORKDIR /build

COPY pom.xml ./
COPY src ./src

RUN mvn clean package -DskipTests

FROM eclipse-temurin:21-jre
WORKDIR /app

ENV PORT=6000
EXPOSE 6000

COPY --from=build /build/target/classes /app/classes

ENTRYPOINT ["java", "-cp", "/app/classes", "lab.tdse.project.homework.MicroSpringBoot"]