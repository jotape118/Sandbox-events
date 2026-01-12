@echo off
setlocal

REM === Ir a /backend desde /frontend/flutter_app/scripts ===
cd /d %~dp0..\..\..\backend

REM === Opcional: fuerza puerto si lo necesitas (si tu app lee SERVER_PORT) ===
REM set SERVER_PORT=8080

REM === Detecta Maven Wrapper o Gradle Wrapper ===
if exist mvnw.cmd (
  echo [backend] Starting with Maven Wrapper...
  call mvnw.cmd spring-boot:run
  goto :eof
)

if exist gradlew.bat (
  echo [backend] Starting with Gradle Wrapper...
  call gradlew.bat bootRun
  goto :eof
)

echo [backend] ERROR: No encontre mvnw.cmd ni gradlew.bat en backend/.
echo Abre backend/ y confirma si usas Maven o Gradle, o agrega el wrapper.
pause
endlocal