# Trevix Stream · OBS con Agora

Cuando **LiveKit Ingress** agota cuota o quieres otro proveedor, TREVIX puede usar **Agora Media Gateway** solo para **OBS** (RTMP). Cámara, voz en vivo y llamadas 1:1 siguen en LiveKit.

## Consola Agora

1. [console.agora.io](https://console.agora.io) → proyecto **TREVIX**.
2. Copia **App ID** y **App Certificate** (Primary certificate).
3. **RESTful API** → genera **Customer ID** y **Customer Secret**.
4. Activa **Media Gateway** / RTMP ingress en el mismo proyecto.
5. Región: elige la más cercana a tus streamers (`na`, `eu`, `ap`). Debe coincidir con el panel admin.

## Panel admin

Admin → **Trevix Stream** → sección **OBS · Agora Media Gateway**:

- **Proveedor RTMP para OBS** → `Agora Media Gateway`
- Completa credenciales y guarda.

En OBS:

- Servidor: `rtmp://rtls-ingress-prod-{region}.agoramdn.com/live`
- Clave: la que muestra la app al **Reintentar** en modo OBS.

## App móvil

- **4.1.0**: servidor y clave OBS funcionan igual vía `trevix-stream/studio/obs/prepare`.
- Ver el vídeo del live OBS como espectador requiere la próxima build con SDK Agora (`join.playback` en el token de sesión).

## Archivos PHP

- `app/Services/Agora/AgoraSettings.php`
- `app/Services/Agora/AgoraObsGateway.php`
- `app/Services/Agora/AgoraObsService.php`
- Delegación en `LiveKitService::prepareObsLive` y `startLive` (modo `obs`).

Despliegue: `scripts/deploy-agora-obs.ps1`.

En producción puedes usar `config/agora.credentials.php` (no versionado) con App ID, certificado y REST; tiene prioridad sobre el panel y evita fallos de cifrado al crear claves OBS.