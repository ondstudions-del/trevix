# Trevix Stream

**Trevix Stream** es el producto unificado de TREVIX para:

| Modo | Uso |
|------|-----|
| **Cámara** | Live desde el móvil (WebRTC) |
| **Voz** | Chat de voz en vivo con invitados al micrófono |
| **OBS** | Retransmisión RTMP desde OBS Studio |
| **Llamadas** | **Audio 1:1** activo (vídeo desactivado por ahora); misma infra LiveKit que lives |

## Capas

| Capa | Rol |
|------|-----|
| **API** `GET/POST /api/v1/trevix-stream/*` | Contrato de producto, sesiones en BD, JWT |
| **Motor realtime** | Salas WebRTC + Ingress RTMP (núcleo en servidor PHP) |
| **App** `mobile/lib/trevix_stream/` | Estudio (`StreamStudioScreen`), cliente API |

La app **4.1+** usa `trevix-stream/*` y, si el servidor responde 404, vuelve a `livekit/*` hasta que producción esté actualizada.

## Panel admin

Menú **Trevix Stream** (`admin/livekit.php`): estadísticas de `live_sessions` (lives/llamadas activas, sesiones, picos, likes, regalos, tabla reciente) y credenciales del motor realtime.

## Endpoints principales

- `GET trevix-stream` — hub / capacidades
- `POST trevix-stream/studio/obs/prepare` — servidor + clave OBS
- `POST trevix-stream/live/start` — iniciar live (`live_mode`: camera \| voice_chat \| obs)
- `POST trevix-stream/calls` — llamada audio (`kind: audio`; vídeo bloqueado en servidor)
- App: icono teléfono solo en **chat 1:1**; entrante: pantalla completa + FCM `livekit_call`
- **Estudio**: modos **Cámara** (vídeo+mic) y **Voz** (solo mic, invitados al micrófono); **OBS** aparte (Agora)
- `POST trevix-stream/sessions/{id}/token` — unirse a sala

Ver también `docs/LIVEKIT.md` (detalle técnico del motor). **OBS con otro proveedor:** `docs/AGORA_OBS.md`.

## Despliegue

Subir con el resto del PHP TREVIX:

- `app/Services/TrevixStream/*`
- `app/Api/Controllers/TrevixStreamController.php`
- `app/Api/routes.php`, `app/Api/Controllers/AppController.php`

Scripts: `scripts/deploy-obs-ingress-fix.ps1`, `scripts/publicar-obs-fix.ps1`.

## App

- Perfil streamer → **Stream Studio** (`StreamStudioScreen`)
- `features.trevix_stream` en `GET app/config` (si falta, la app usa `features.livekit`)