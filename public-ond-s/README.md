# Portal ond-s.com

## Producción (recomendado)

1. Migración `_migrate_063.php` en el servidor TREVIX.
2. Cuenta **@onds** con publicaciones **públicas** (sin comunidad).
3. **Apex ond-s.com** (elige una):
   - **A)** Sube manualmente en hPanel (`ond-s.com` → Archivos) `index.php` + `.htaccess` de esta carpeta a `public_html/`, con TREVIX en `public_html/trevix/`.
   - **B)** Redirección 301 en hPanel: `ond-s.com` → `https://trevix.ond-s.com/onds-home.php` (archivo `onds-home.php` en el árbol trevix).
4. TUS automático a `public_html` de ond-s.com puede devolver **401**; tras desplegar trevix, ejecuta una vez `https://ond-s.com/trevix/_onds_install_root.php?t=cl063r-` + SHA256(`onds-install-root-2026`) (copia `index.php` + `.htaccess` desde `trevix/onds-root-bootstrap/`). Opción B: redirección 301 en hPanel.

URLs: [treviix.app/onds.php](https://treviix.app/onds.php) · [trevix.ond-s.com/onds-home.php](https://trevix.ond-s.com/onds-home.php)