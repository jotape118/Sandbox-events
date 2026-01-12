@echo off
setlocal

REM ==========================
REM CONFIG
REM ==========================
set API_BASE_URL=http://192.168.1.89:8080
set DEVICE_ID=RZCX511LSHH

REM ==========================
REM 1) INFRA
REM ==========================
cd /d %~dp0..\..\..\infra
start "Infra (Postgres)" cmd /k docker compose up -d

REM ==========================
REM 2) BACKEND
REM ==========================
cd /d %~dp0..\..\..\backend

if exist mvnw.cmd (
  start "Backend (Spring)" cmd /k mvnw.cmd spring-boot:run
) else if exist gradlew.bat (
  start "Backend (Spring)" cmd /k gradlew.bat bootRun
) else (
  echo [backend] ERROR: No encontre mvnw.cmd ni gradlew.bat en backend/
  pause
)

REM ==========================
REM 3) FRONTEND (WEB + MOBILE)
REM ==========================
cd /d %~dp0..

start "Flutter Web"    cmd /k flutter run -d chrome --dart-define=API_BASE_URL=%API_BASE_URL%
start "Flutter Mobile" cmd /k flutter run -d %DEVICE_ID% --dart-define=API_BASE_URL=%API_BASE_URL%

endlocal
