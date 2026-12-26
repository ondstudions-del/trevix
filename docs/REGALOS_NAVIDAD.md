# 🎄 REGALOS DE NAVIDAD

Función de temporada: cada persona crea una publicación con su árbol 3D y sus amigos le dejan regalos con
dinero del monedero. Los regalos son secretos hasta que termina la temporada; entonces se abren uno a uno y el
valor (menos la comisión de TREVIX) se acredita al monedero de quien lo recibe.

## Temporada

- Del **1 de diciembre 00:00** al **1 de enero 00:00** en `xmas_timezone` (por defecto `America/Bogota`).
- La temporada del año se crea sola la primera vez que alguien la consulta (`XmasService::season()`); el panel
  puede cambiar fechas, pausarla o crear la de otro año. Historial: una fila por año en `xmas_seasons`.
- Estados: `upcoming` (antes del inicio), `active` (se crean árboles y se envían regalos), `opening` (terminó:
  solo se abren) y `disabled` (apagada en el panel).
- Al pasar a `opening` se avisa una sola vez a quien tiene regalos pendientes («🎄 ¡ES HORA DE ABRIR TUS REGALOS!»).

## Dinero (escrow)

1. **Enviar**: se cobra el total al remitente (`wallet_transactions.type = xmas_gift_sent`) y cada regalo queda
   `pending` con una fila `hold` en `xmas_ledger`. Los administradores con monedero infinito envían regalos de
   demostración (`is_demo = 1`) que no mueven dinero.
2. **Abrir** (solo quien recibe y solo después de `ends_at` con la hora del servidor): `pending → credited` con
   `UPDATE … WHERE status IN (…)` dentro de una transacción `FOR UPDATE`; se acredita el neto
   (`xmas_gift_opened`) y se registran `release` y `commission`. `UNIQUE(gift_id, kind)` impide acreditar dos veces.
3. **Reembolsar** (panel, solo pendientes): se devuelve el precio al remitente (`xmas_gift_refund`) y se registra
   `refund`.
4. **Conciliación**: panel › Navidad › Fraude y conciliación lista los regalos cuyo libro mayor no cuadra.

Precios válidos, comisión y largo de la nota se validan en el servidor (panel › Navidad › Configuración).
Un envío lleva `batch_key` (32 hex): si la app reintenta, no se cobra dos veces.

## Secreto

`XmasService::presentGift()` decide qué ve cada quien: el dueño del árbol solo ve el diseño de los pendientes
(color, tamaño, textura y moño, para dibujarlos en 3D); el remitente ve lo suyo completo; al abrirlo, el dueño
ve remitente, nota, valor, comisión y neto. El aviso de regalo recibido nunca lleva valor ni nota.

## Moderación y antifraude

- Notas con palabras bloqueadas (lista base + panel) se rechazan; enlaces, teléfonos o correos se marcan
  (`note_flagged`) para revisión.
- Límites: `xmas_send` 40/h, `xmas_tree` 6/h, `xmas_open` 300/h; hasta `xmas_batch_max` (20) regalos por envío.
- Panel › Navidad › Fraude: pares remitente → destinatario con 25+ regalos o US$ 100+ en la temporada.
- Bloqueos entre cuentas ocultan el árbol y no permiten regalar.

## Archivos

| Parte | Archivos |
|---|---|
| Base de datos | `database/migrations/079_regalos_navidad.sql`, `_migrate_079_xmas.php` (amplía los ENUM de `wallet_transactions.type` y `notifications.type`) |
| Servidor | `app/Models/Xmas.php`, `app/Services/XmasService.php`, `app/Api/Controllers/XmasController.php`, rutas `xmas/*` y `me/xmas/*` |
| Web | `xmas.php`, `app/Controllers/XmasController.php`, `app/Views/pages/xmas.php`, `assets/xmas/*` (escena 3D compartida `xmas-scene.js`) |
| Panel | `admin/xmas.php`, `app/Controllers/Admin/XmasController.php`, `app/Views/admin/xmas.php` |
| App | `mobile/lib/core/xmas.dart` (API + `XmasStore`), `mobile/lib/screens/xmas/*`, `mobile/assets/xmas/` |

## Recursos 3D en el teléfono

`XmasStore` copia `index.html`, `xmas-scene.js`, `three.min.js` y `GLTFLoader.js` a `Documents/xmas` y descarga
una sola vez los modelos GLB que lista `GET xmas/assets` (cuantizados y con texturas WebP, ~5 MB en total). Un
servidor local en `127.0.0.1` los sirve a la WebView; si `ASSET_VERSION` sube, la app vuelve a descargarlos.
`assets/xmas/xmas-scene.js` y `mobile/assets/xmas/xmas-scene.js` deben ser idénticos.
