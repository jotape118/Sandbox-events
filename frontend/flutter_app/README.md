# Sandbox Events

## Requisitos
- Java + Maven/Gradle (según tu backend)
- Docker (Postgres)
- Flutter SDK
- Un celular Android con depuración USB activa (opcional)

## Levantar Infra (Postgres)
Desde `infra/`:
```bash
docker compose up -d
Levantar Backend
Levanta el backend en el puerto 8080.
Asegúrate de que escuche en LAN (para el celular) y no solo en localhost.

Levantar Frontend (Flutter)
Los scripts están en:
frontend/flutter_app/scripts/

Web
run_web.bat

Móvil (Android)
run_mobile.bat

Web + Móvil al tiempo
run_both.bat

## Notas importantes
Celular y PC deben estar en la misma red WiFi.

El API_BASE_URL debe apuntar a la IP LAN del PC (ej: http://192.168.1.89:8080).

Si el celular no conecta, casi siempre es firewall del PC bloqueando el puerto 8080.