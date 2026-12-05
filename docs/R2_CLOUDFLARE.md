# TREVIX · Multimedia en Cloudflare R2

Hostinger sigue siendo **API + MySQL**. Los archivos públicos (`uploads/*`) se copian a **R2** y la app los sirve por **CDN**.

## 1. Activar R2 (una vez)

1. [Cloudflare Dashboard → R2](https://dash.cloudflare.com/?to=/:account/r2/overview)
2. Acepta términos / activa R2 en la cuenta **ondstudions@gmail.com**.

## 2. Bucket y acceso público

1. **Create bucket** → nombre `trevix-media` (o el de `config`).
2. Bucket → **Settings** → **Public access** → dominio `r2.dev` o **Custom domain** (`cdn.treviix.app` cuando `treviix.app` esté en Cloudflare DNS).

URL pública actual del bucket: `https://pub-5d48b7414e684f979a58ffcd613ff0ae.r2.dev` → `cdn_url` en credenciales.

## 3. Credenciales R2

Dos opciones en `config/r2.credentials.php` (solo en el servidor):

| Modo | Campos | Uso |
|------|--------|-----|
| **API token** (`cfat_…` / cuenta) | `api_token` | `R2ApiClient` (REST). Ya desplegado en producción. |
| **S3** | `access_key_id` + `secret_access_key` | `R2Client` (recomendado a largo plazo). |

R2 → **Manage R2 API Tokens** → **Create Account API token** → **Object Read & Write** en `trevix-media`.

## 4. Credenciales en el servidor

En `public_html/trevix/config/`:

```bash
cp r2.credentials.php.example r2.credentials.php
# Editar access_key, secret y cdn_url
```

No subir `r2.credentials.php` a git.

**Importante:** en Hostinger conviene usar **claves S3** de «Manage R2 API Tokens» (`access_key_id` + `secret_access_key`). Un `api_token` de cuenta caducado o sin permiso R2 devuelve **HTTP 401** al subir; la migración lo verás como `ERR … Unauthorized` y el purge seguirá en `SKIP (CDN 404)` hasta que la subida funcione. Rotar tokens viejos en Cloudflare.

## 5. Migrar archivos viejos

**Opción A (recomendada en Windows):** crea el token en Cloudflare y ejecuta en PowerShell:

```powershell
cd "c:\Users\USER\Desktop\trevix 2.0"
.\scripts\enable-trevix-r2.ps1
```

Sube `config/r2.credentials.php`, verifica con `_r2_smoke.php` y migra por lotes con `_migrate_r2_mirror.php`.

**Opción B:** solo en el servidor (SSH):

```bash
php bin/mirror-uploads-to-r2.php
```

**Opción C:** desde tu PC sin SSH (descarga treviix.app → R2):

```powershell
$env:TREVIX_R2_ACCESS_KEY = '...'
$env:TREVIX_R2_SECRET_KEY = '...'
.\scripts\r2-migrate-all-local.ps1
```

## Si la app no muestra fotos o videos

Suele pasar cuando la API devuelve URLs del CDN (`pub-….r2.dev`) pero el archivo **aún no está en R2** (solo en disco de Hostinger).

**Comportamiento actual del servidor (desde Alpha R2):**

- Si el archivo **sigue en** `uploads/` en Hostinger → la API usa `https://treviix.app/uploads/…` (la app vuelve a verlo).
- Si **ya no está en disco** (migrado y borrado local) → la API usa el CDN de R2.

Con **`remove_local_after_sync: true`** (recomendado si te queda poco disco en Hostinger), tras cada subida exitosa a R2 se **borra** el archivo local. Para el histórico ya migrado: `_purge_local_uploads_r2.php` (solo borra si el CDN responde 200).

## 6. Comportamiento

| Ruta | Dónde |
|------|--------|
| `uploads/*` | R2 + URL CDN en la API |
| `storage/chat`, `storage/proofs` | Disco Hostinger (privado) |

Nuevas subidas: validación en PHP → disco → **mirror** a R2. Con `remove_local_after_sync: true` se borra la copia local tras subir (solo cuando todo esté migrado).

## Cursor / MCP

MCP `cloudflare` en `.cursor/mcp.json` para gestionar recursos desde el agente (OAuth en Cursor).