<#
.SYNOPSIS
  Despliega LiveKit autogestionado (Server + Ingress RTMP + Redis + Caddy) en el VPS de TREVIX.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\deploy-livekit-selfhost.ps1 -VmIp 1.2.3.4

.NOTES
  Requiere: VPS Ubuntu/Debian con acceso root por llave SSH
  (%TEMP%\trevix-vps\id_ed25519_trevix_livekit por defecto; generar con
  ssh-keygen -t ed25519 -f %TEMP%\trevix-vps\id_ed25519_trevix_livekit).
  DNS live.treviix.app debe apuntar ya al VPS para que Caddy emita el TLS.
  Al terminar deja %TEMP%\trevix-vps\livekit.credentials.php listo para subir
  a config/ en el hosting web (Hostinger MCP hosting_files_upload). No commitear.
#>
param(
    [Parameter(Mandatory = $true)][string]$VmIp,
    [string]$KeyPath = "$env:TEMP\trevix-vps\id_ed25519_trevix_livekit",
    [string]$Domain = "live.treviix.app",
    [int]$SshPort = 22
)
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$src = Join-Path $root "deploy\livekit-selfhost"
$remote = "root@${VmIp}"
$sshOpts = @("-i", $KeyPath, "-p", "$SshPort", "-o", "StrictHostKeyChecking=accept-new")

Write-Host "== Carpeta remota ==" -ForegroundColor Cyan
& ssh @sshOpts $remote "mkdir -p /opt/trevix-live"
if ($LASTEXITCODE -ne 0) { throw "SSH falló; revisa IP, puerto y llave." }

Write-Host "== Copiando stack ==" -ForegroundColor Cyan
$files = @("docker-compose.yml", "livekit.yaml.template", "ingress.yaml.template", "Caddyfile", "install.sh")
foreach ($f in $files) {
    & scp -i $KeyPath -P $SshPort -o StrictHostKeyChecking=accept-new (Join-Path $src $f) "${remote}:/opt/trevix-live/$f"
    if ($LASTEXITCODE -ne 0) { throw "scp falló en $f" }
}

Write-Host "== Instalando (puede tardar unos minutos) ==" -ForegroundColor Cyan
& ssh @sshOpts $remote "chmod +x /opt/trevix-live/install.sh && cd /opt/trevix-live && ./install.sh"
if ($LASTEXITCODE -ne 0) { throw "install.sh falló en el VPS." }

Write-Host "== Leyendo claves del VPS ==" -ForegroundColor Cyan
$secrets = & ssh @sshOpts $remote "cat /opt/trevix-live/secrets.env"
$kv = @{}
foreach ($line in $secrets) {
    if ($line -match '^([^=]+)=(.*)$') { $kv[$matches[1].Trim()] = $matches[2].Trim() }
}
if (-not $kv["LIVEKIT_API_KEY"] -or -not $kv["LIVEKIT_API_SECRET"]) { throw "No llegaron las claves del VPS." }

$outDir = Split-Path -Parent $KeyPath
$credPath = Join-Path $outDir "livekit.credentials.php"
$cred = @"
<?php
declare(strict_types=1);

return [
    'app' => [
        'livekit' => [
            'url'        => 'wss://$Domain',
            'api_key'    => '$($kv["LIVEKIT_API_KEY"])',
            'api_secret' => '$($kv["LIVEKIT_API_SECRET"])',
        ],
    ],
];
"@
Set-Content -Path $credPath -Value $cred -Encoding utf8

Write-Host ""
Write-Host "OK. LiveKit propio en https://$Domain" -ForegroundColor Green
Write-Host "Archivo para el hosting web (NO commitear; subir a config/livekit.credentials.php): $credPath"
Write-Host "Puertos que deben estar abiertos en el firewall del VPS: 80, 443, 7881/tcp, 7882/udp, 1935/tcp (OBS RTMP), 22/tcp."
