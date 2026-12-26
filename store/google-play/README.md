# Ficha Google Play — TREVIX

Pack listo para pegar/subir en [Play Console](https://play.google.com/console).  
Paquete de app: `com.ondsc.trevix` · AAB: `APPS TREVIX/ABB 4.3.28.aab`

## Contenido

| Qué | Dónde |
|-----|--------|
| Título, corta, completa, novedades (ES) | [`es-419/`](es-419/) |
| Title, short, full, what’s new (EN) | [`en-US/`](en-US/) |
| Icono 512×512 | [`graphics/icon-512.png`](graphics/icon-512.png) |
| Feature graphic 1024×500 | [`graphics/feature-graphic-1024x500.png`](graphics/feature-graphic-1024x500.png) |
| Capturas teléfono 1080×1920 (×8) | [`graphics/phone/01.png`](graphics/phone/) … `08.png` |
| Vídeo promo (archivo) | [`../../Video/TREVIX_Promo_1080.mp4`](../../Video/TREVIX_Promo_1080.mp4) |

Regenerar gráficos:

```powershell
python store/google-play/build_listing_assets.py
```

## Checklist Play Console

### 1. Ficha de Play Store (principal)
1. Crea o abre la app **TREVIX** (`com.ondsc.trevix`).
2. **Configuración de la tienda → Ficha principal de la tienda**.
3. Idioma predeterminado: **español (Latinoamérica)** `es-419` (o el más cercano disponible).
4. Pega desde `es-419/`:
   - `title.txt` → Nombre de la app (≤30)
   - `short.txt` → Descripción breve (≤80)
   - `full.txt` → Descripción completa (≤4000)
5. Añade traducción **inglés (Estados Unidos)** `en-US` y pega los `.txt` de `en-US/`.
6. **Gráfico de funciones:** `graphics/feature-graphic-1024x500.png`
7. **Icono:** `graphics/icon-512.png`
8. **Capturas de teléfono:** sube `graphics/phone/01.png` … `08.png` en ese orden (mínimo 2).
9. **Vídeo promocional:**
   1. Sube `Video/TREVIX_Promo_1080.mp4` (o `TREVIX_Promo_1080x1080.mp4`) a YouTube como **no listado**.
   2. Copia la URL `https://www.youtube.com/watch?v=…` en el campo de vídeo de la ficha.
10. Categoría: **Social**.
11. Correo de contacto / sitio web: usa el de OOODAAA / `https://treviix.app`.
12. Política de privacidad: `https://treviix.app/legal.php?doc=privacidad`

### 2. Novedades del lanzamiento
En cada versión (p. ej. 4.3.28), pega `es-419/whats_new.txt` y `en-US/whats_new.txt` en “Novedades de esta versión”.

### 3. Clasificación de contenido
Cuestionario IARC: marca redes sociales, contenido generado por usuarios, chat, posible contenido inapropiado (moderación/reportes). Guarda el certificado.

### 4. Público objetivo y contenido
- Grupo de edad según política (si hay UGC y chat, suele ser **13+** / Teen según mercado).
- Declara si la app está dirigida a niños (TREVIX **no** es app infantil).

### 5. Seguridad de los datos (Data safety)
Declara de forma honesta según el producto actual, típicamente:
- **Recopila:** cuenta (email, nombre de usuario), contenido de usuario (posts, mensajes), identificadores de dispositivo / push, compras (Google Play Billing), datos de uso/analítica si aplica.
- **Finalidad:** funcionalidad de la app, comunicaciones, prevención de fraude/seguridad, personalización.
- **Cifrado en tránsito:** sí (HTTPS).
- **Eliminación de cuenta:** indica si el usuario puede borrar la cuenta desde la app/ajustes o pidiendo al soporte (ajusta a la realidad de TREVIX).
- **Compartido con terceros:** solo lo que realmente compartáis (p. ej. pasarelas de pago, FCM).

### 6. Producción
1. Crea un lanzamiento de producción (o prueba interna/cerrada primero).
2. Sube `ABB 4.3.28.aab` desde `C:\Users\USER\Desktop\APPS TREVIX`.
3. Revisa permisos declarados vs. el manifiesto.
4. Envía a revisión.

## Orden de capturas

1. FEED  
2. REELS  
3. CHATS  
4. EN VIVO  
5. COMUNIDADES  
6. PERFIL  
7. THE BATTLE DRAGONS  
8. EXPLORA  

## Notas ASO
- Título limpio **TREVIX** (máxima marca).
- La descripción corta ES tiene exactamente 80 caracteres; no alargues el lema.
- No abuses de keywords repetidas; Play penaliza el keyword stuffing.
- Tras publicar, mide búsquedas en Play Console → Crecimiento de la ficha y itera short/full.
