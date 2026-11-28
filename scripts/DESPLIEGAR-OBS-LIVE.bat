@echo off
title TREVIX - Desplegar OBS LiveKit
cd /d "%~dp0.."
echo.
echo 1) En Cursor, pide credenciales TUS Hostinger y guarda en:
echo    %%TEMP%%\trevix-deploy\tus-onds-trevix-fresh.json
echo.
echo 2) Despliegue directo PHP...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0deploy-obs-ingress-fix.ps1"
if %ERRORLEVEL% EQU 0 goto done
echo.
echo Si TUS fallo, sube _migrate_obs_ingress_062.php al hosting y abre la URL del migrate.
pause
exit /b %ERRORLEVEL%
:done
echo.
echo Despliegue OK. App: modo OBS -^> Reintentar.
pause