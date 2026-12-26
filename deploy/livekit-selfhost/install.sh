#!/usr/bin/env bash
# TREVIX · Instalación LiveKit autogestionado en el VPS (Ubuntu/Debian, como root).
# Genera claves propias, renderiza las configs y levanta: redis + livekit + ingress + caddy.
set -euo pipefail

cd "$(dirname "$0")"

# --- Docker si falta ---
if ! command -v docker >/dev/null 2>&1; then
  echo "Instalando Docker…"
  curl -fsSL https://get.docker.com | sh
fi

# --- Secretos propios (solo quedan en el VPS, chmod 600) ---
if [ ! -f secrets.env ]; then
  API_KEY="trevix$(openssl rand -hex 6)"
  API_SECRET="$(openssl rand -hex 32)"
  umask 077
  printf 'LIVEKIT_API_KEY=%s\nLIVEKIT_API_SECRET=%s\n' "$API_KEY" "$API_SECRET" > secrets.env
  chmod 600 secrets.env
  echo "Claves generadas en secrets.env"
fi
# shellcheck disable=SC1091
source secrets.env

# --- Configs reales desde plantillas ---
render() {
  sed -e "s/__API_KEY__/${LIVEKIT_API_KEY}/g" -e "s/__API_SECRET__/${LIVEKIT_API_SECRET}/g" "$1" > "$2"
  chmod 600 "$2"
}
render livekit.yaml.template livekit.yaml
render ingress.yaml.template ingress.yaml

# --- Levantar stack ---
docker compose pull
docker compose up -d

echo
echo "Listo. Servicios:"
docker compose ps
echo
echo "Siguiente paso TREVIX: subir config/livekit.credentials.php al servidor web"
echo "con url=wss://live.treviix.app y las claves de secrets.env (ver docs/LIVEKIT_SELFHOST.md)."
