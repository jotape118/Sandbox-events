@echo off
setlocal

REM === Cambia esta IP si tu PC cambia de red ===
set API_BASE_URL=http://192.168.1.89:8080

REM === Tu device ID (lo sacas de: flutter devices) ===
set DEVICE_ID=RZCX511LSHH

cd /d %~dp0..

flutter run -d %DEVICE_ID% --dart-define=API_BASE_URL=%API_BASE_URL%

endlocal