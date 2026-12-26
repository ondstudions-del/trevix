# Trevix Stream · LiveKit autogestionado (OBS + cámara + audio)

TREVIX usa **su propio servidor LiveKit** (open source, Apache 2.0) en un VPS:

- **OBS** entra por RTMP al servicio **LiveKit Ingress** (sin la cuota de 2 Ingress del plan gratis en la nube).
- **Cámara, voz en vivo y llamadas 1:1** siguen con el mismo SDK de LiveKit en la app.
- La app **no cambia**: recibe la URL `wss://` desde el servidor (`features.trevix_stream.realtime_url`). Solo cambia `config/livekit.credentials.php` en el hosting web.
- Agora queda como respaldo histórico (proveedor OBS en `livekit`); no se necesita su cuenta suspendida.

## Infraestructura

| Pieza | Dónde |
|---|---|
| VPS (KVM 4: 4 CPU / 16 GB / 200 GB, Hostinger) | Elige el data center más cercano a tus streamers |
| DNS `live.treviix.app` A → IP del VPS | Panel DNS del dominio `treviix.app` |
| TLS + reverse proxy | Caddy en el VPS (certificado Let's Encrypt automático) |
| LiveKit Server | Docker `livekit/livekit-server` |
| Ingress RTMP/WHIP | Docker `livekit/ingress` (host network) |
| Redis | Docker `redis:7-alpine` (solo loopback) |
| Archivos del stack | `deploy/livekit-selfhost/` en este repo |

### Puertos públicos del firewall (VPS)

| Puerto | Uso |
|---|---|
| 22/tcp | SSH (ideal: restringir a tu IP) |
| 80/tcp, 443/tcp+udp | Caddy → `wss://live.treviix.app` y API Twirp de TREVIX |
| 7881/tcp | ICE/TCP de respaldo WebRTC |
| 7882/udp | ICE/UDP (media de cámara/audio Espectadores entran por aquí) |
| 1935/tcp | RTMP de OBS |
| 7885/udp | Sesiones WHIP del Ingress (solo si se usa WHIP) |

No exponer 7880 (queda tras Caddy en `127.0.0.1`) ni 6379 (Redis).

## Despliegue (una vez)

1. **Comprar/aprovisionar el VPS** en Hostinger (KVM 4 mensual). Plantilla Ubuntu 24.04 o Debian 12. Añade tu llave SSH pública al crear la VM
   (`%TEMP%\trevix-vps\id_ed25519_trevix_livekit.pub`, generada con
   `ssh-keygen -t ed25519 -f %TEMP%\trevix-vps\id_ed25519_trevix_livekit`).
2. **DNS**: registro `A` de `live` en `treviix.app` → IP pública del VPS. Espera propagación (Caddy necesita resolver el dominio para emitir el TLS).
3. **Firewall del VPS**: abre los puertos de la tabla.
4. **Despliegue**:

   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\deploy-livekit-selfhost.ps1 -VmIp <IP_DEL_VPS>
   ```

   Sube `deploy/livekit-selfhost/` a `/opt/trevix-live`, genera las claves (`secrets.env`, chmod 600), renderiza `livekit.yaml`/`ingress.yaml` y levanta todo con Docker Compose.
5. **TREVIX web**: sube el `livekit.credentials.php` generado (queda en `%TEMP%\trevix-vps\`) a `config/livekit.credentials.php` en producción (Hostinger MCP `hosting_files_upload`, dominio `trevix.ond-s.com`, `overwrite: true`). Nunca commitear ese archivo.
6. **Verificación**: sube temporalmente `_livekit_diag.php` a la raíz web y abre `/_livekit_diag.php?t=TOKEN` (token en el archivo). Debe responder `ok: true` con la URL RTMP del VPS. Borra el script al terminar.
7. **App**: sin recompilar. En modo OBS de la app, **Reintentar** debe mostrar servidor `rtmp://<host-del-vps>:1935/live` y clave.

## Operación

- Logs: `ssh root@<VPS> 'cd /opt/trevix-live && docker compose logs -f livekit ingress'`
- Reiniciar: `docker compose restart`
- Actualizar: `docker compose pull && docker compose up -d`
- Renovación: vigila la suscripción VPS en Hostinger (la autorrenovación mensual mantiene el servicio; si se pausa, OBS y las salas caen con él).
- Respaldos: el estado importante vive en Redis (salas/ingress efímeros) — no hay datos que migrar; conservar `secrets.env` y los `.yaml` generados.

## OBS

- Servidor: el que muestra la app (p. ej. `rtmp://live.treviix.app:1935/live` o la IP que devuelva el Ingress).
- Clave de retransmisión: la que genera TREVIX por sala/host.
- Perfil de entrada (PHP `LiveKitIngress`): 720p30, 3 capas simulcast, transcodificación activada. 4 CPU alcanzan para 1–2 OBS simultáneos; si sube la concurrencia, reduce a 2 capas o amplía el VPS.
