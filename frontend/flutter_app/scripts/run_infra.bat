@echo off
setlocal

REM === Ir a /infra desde /frontend/flutter_app/scripts ===
cd /d %~dp0..\..\..\infra

echo [infra] docker compose up -d
docker compose up -d

echo [infra] DONE
endlocal