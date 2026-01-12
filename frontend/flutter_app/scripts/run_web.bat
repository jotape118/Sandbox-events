@echo off
setlocal

REM === Cambia esta IP si tu PC cambia de red ===
set API_BASE_URL=http://192.168.1.89:8080

REM Ir a la carpeta raíz del flutter_app (scripts/..)
cd /d %~dp0..

flutter run -d chrome --dart-define=API_BASE_URL=%API_BASE_URL%

endlocal