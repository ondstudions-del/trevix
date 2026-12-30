# TREVIX · Versiones de la app

## Regla

- Cada versión que se publica con cambios en la app suma una décima: Alpha 1.2, 1.3 … 1.9 y después 2.0
  (luego 2.1 … 2.9, 3.0, etc.).
- La versión vive en dos sitios que deben coincidir (GitHub Actions falla si no coinciden):
  - `mobile/pubspec.yaml`: `version: X.Y.0+N`, donde `N` es el número de compilación de Android (sube siempre).
  - `mobile/lib/core/config.dart`: `AppConfig.version = 'Alpha X.Y'` (se muestra en Ajustes de la app).
- El Release de iOS en GitHub se llama «TREVIX iOS Alpha X.Y · compilación R».

## UNIVERSE 6.0.33 (compilación de Android 252)
- Las publicaciones de solo música vuelven a mostrar la portada y el disco. La canción suena sola en silencio y el botón del altavoz quita el silencio.
- Las publicaciones +18 vuelven a salir desenfocadas hasta que se confirma «Mirar».
- Las publicaciones exclusivas bloqueadas tienen un diseño más claro, con el creador, el precio y el botón Suscríbete.
- IX pasa a la cuenta @ix1, como IA oficial. Comenta cuando la mencionan, lee fotos y notas de voz, y habla con naturalidad.
- El chat y el perfil de IX conservan el diseño anterior y ahora muestran la imagen nueva de IX.
- El chat con IX vuelve a responder, no pide cifrado, y al abrir el perfil se muestra @ix1. Los enlaces del perfil se ven cortos.
- @soport queda solo como la marca TREVIX, sin respuestas de IX. La bienvenida a cada cuenta nueva la envía @ix1 de parte de OOODAAA.

## UNIVERSE 6.0.32 (compilación de Android 251)
- Publicaciones programadas: se elige fecha y hora y el servidor las publica solas. Se gestionan en «Programadas», dentro de los borradores del perfil.
- Mapa 3D de la última ubicación en la información del chat, con ajuste para mostrarlo a amigos, seguidores o a nadie.
- Nuevo diseño animado para las encuestas y para las publicaciones de solo música.
- Los enlaces de grupo en los chats se muestran como tarjeta y las fotos ocupan todo el ancho de la burbuja.
- Estado activo más preciso y última conexión bajo el nombre del chat.

## UNIVERSE 6.0.31 (compilación de Android 250)
- El creador de un grupo puede eliminarlo desde la información del chat. Antes de borrarse, el grupo pasa a revisión de TREVIX ODA-DS.
- En el panel del equipo, «Grupos en eliminación» permite revisar el contenido y decidir: sin sanción, restricción parcial, suspensión o eliminación de las cuentas del creador, los administradores y los moderadores.
- «Estado de la cuenta» muestra con nombres claros las funciones restringidas.

## UNIVERSE 6.0.30 (compilación de Android 249)
- La bienvenida a UNIVERSE 6.0 tiene música, un fondo cinematográfico, cambios de color y nuevas transiciones.
- La bienvenida incluye una demostración de Liquid Glass con un interruptor para activarlo o desactivarlo.

## UNIVERSE 6.0.29 (compilación de Android 248)
- Bienvenida animada a TREVIX UNIVERSE 6.0 para quienes ya tenían la app instalada. Se muestra una sola vez y se puede repetir desde Ajustes › «Novedades de UNIVERSE 6.0».
- Incluye un saludo en varios idiomas, las novedades de la versión con figuras holográficas, la despedida de OND-S y la llegada de OOODAAA, OOODAAA STUDIONS y ODA-DS.
- El feed «Para ti» ordena mejor las publicaciones según los gustos de cada persona (mejora del servidor).

## UNIVERSE 6.0.28 (compilación de Android 247)
- 12 temas y 12 fondos nuevos para los chats, y 4 fondos 3D que se mueven al inclinar el teléfono.
- Los enlaces de grupo en publicaciones muestran la portada, la foto, los miembros y el botón «Unirse al grupo».
- «Contenido enviado» se organiza por categorías y por mes.
- Los administradores de grupos pueden elegir los permisos de los miembros.
- TREVIX felicita a cada persona en su cumpleaños con una carta animada.
- Vidrio líquido en los accesos rápidos del chat y control de transparencia en Ajustes › Apariencia.
- Nueva animación para los interruptores.

## UNIVERSE 6.0.27 (compilación de Android 246)
- Nueva bandeja de notificaciones con filtros, acciones rápidas, sugerencias y opción para silenciar personas, comunidades y grupos.
- Los videos de los chats se ven mejor en la burbuja, se reproducen solos sin sonido y se abren en un visor nuevo.
- Se puede editar un video ya enviado en un chat.
- El editor de video tiene mejor contraste y un estilo más claro.
- El vidrio líquido es más transparente, sus animaciones son más fluidas y los controles se leen mejor.
- En Ajustes del grupo se pueden ocultar los avisos de acciones del grupo.
- Los grupos y las comunidades admiten GIF como foto de perfil y portada.
- El marco discontinuo queda solo para las publicaciones temporales.
- «Traducir» pasa al menú de los tres puntos en publicaciones y comentarios.

## UNIVERSE 6.0.26 (compilación de Android 245)
- El vidrio líquido es más transparente y tiene animaciones más elásticas al tocarlo y al cambiar de pestaña.
- Al tocar una imagen elegida para publicar se abre un editor sencillo para usarla como GIF o estática y cambiar su dirección.

## UNIVERSE 6.0.25 (compilación de Android 244)
- El carrusel clásico ocupa siempre todo el ancho del feed y recuerda la foto en la que ibas.
- El feed se desplaza sin saltos y carga antes las siguientes publicaciones y sus imágenes.

## UNIVERSE 6.0.24 (compilación de Android 243)
- Las fotos y los videos del feed vuelven a su tamaño compacto y conservan sus distintas proporciones.
- En los carruseles, cada foto o video se ajusta al mismo marco.

## UNIVERSE 6.0.23 (compilación de Android 242)
- Las fotos live se convierten en GIF al publicarlas.
- Los Reels solo admiten videos y vuelven a la vista previa sencilla. El editor de contenido queda para los chats, con un diseño nuevo.
- Menor consumo de datos, feed guardado para abrirlo al instante y opción de Ahorro de datos en Ajustes.
- Invitaciones a comunidades con notificación para la persona invitada.
- El feed admite proporciones de 9:16 a 2.39:1 y tiene animaciones más fluidas.
- Nuevo visor de imágenes con menú, Me gusta, Comentar y Compartir.
- Se puede anclar una publicación en el perfil.
- Bloqueo de mensajes spam con carpeta Spam y mensajes automáticos de bienvenida y ausencia.

## UNIVERSE 6.0.22 (compilación de Android 241)
- El audio de los lives sale por el altavoz y el anfitrión puede girar la cámara durante el directo.
- Las fotos en movimiento se reproducen en Reels. Solo las fotos live tienen movimiento; las demás quedan fijas.
- El editor de contenido queda solo en chats y Reels. Publicaciones e historias usan el archivo original.
- Se puede añadir música a fotos, fotos en movimiento y videos desde el editor de Reels.
- Las publicaciones aceptan GIF de la galería del teléfono. GIPHY queda para stickers, que ahora son más pequeños.
- La hoja de opciones de las publicaciones se lee mejor con el vidrio líquido.

## UNIVERSE 6.0.21 (compilación de Android 240)
- Las publicaciones ocultas consecutivas muestran sus partículas al aparecer en el feed.
- Las notificaciones abren los lives activos o muestran un aviso con el perfil del anfitrión si el live terminó.
- Los emojis de TREVIX se muestran como imágenes en iOS, incluidas las reacciones de los mensajes.
- El vidrio líquido es un poco más transparente.

## UNIVERSE 6.0.20 (compilación de Android 239)
- Las partículas de las publicaciones ocultas se mueven suavemente.
- Nueva pantalla para crear publicaciones, más ordenada, con una sola galería para fotos, videos, cámara y collage.
- Editor común para fotos, videos, collages y fotos animadas antes de subirlos a publicaciones, historias, chats, Reels y comentarios.
- Nueva barra de carga al publicar, con miniatura, etapa, porcentaje y acceso al borrador si falla.

## UNIVERSE 6.0.19 (compilación de Android 238)
- Animaciones más fluidas en el vidrio líquido, los botones y la barra inferior.
- Texto de las publicaciones más legible y expansión suave de los textos largos.
- Las publicaciones ocultas muestran partículas estáticas tomadas del propio contenido, que se dispersan al tocarlas.
- Las publicaciones temporales del feed se muestran en una burbuja discontinua con el tiempo restante.

## UNIVERSE 6.0.18 (compilación de Android 237)
- Toda la app respeta el ajuste de Liquid glass de Apariencia y accesibilidad. Al desactivarlo, se muestra el diseño original.

## UNIVERSE 6.0.17 (compilación de Android 236)
- El feed se actualiza al tirar hacia abajo con el mismo indicador del perfil.
- En las publicaciones, el @usuario va debajo del nombre. La comunidad, la hora y la marca de editado aparecen junto al nombre.
- Vidrio líquido en la lista de chats y en las conversaciones.

## UNIVERSE 6.0.16 (compilación de Android 235)
- Al tocar un video del feed, Reels continúa con el mismo reproductor y activa el audio, aunque el video todavía estuviera cargando. Al volver al feed, el video sigue en silencio.
- Los campos de escritura muestran los emojis insertados con las mismas imágenes del selector.
- Vidrio líquido con refracción en los bordes para los botones de Reels, búsqueda y mensajes y para la barra inferior. El menú superior del inicio es transparente.

## UNIVERSE 6.0.15 (compilación de Android 234)
- Liquid glass propio: cristal claro, el fondo se lee y el filo es fino, con un toque del degradado TREVIX. Sin brillo que recorra las barras.
- Las sugerencias del feed siguen el formato de Threads: foto grande, seguidores, amigos en común y el botón Seguir.
- En el post, el + para seguir queda a la derecha del avatar.
- En publicaciones de música, el disco gira mientras suena y la tarjeta toma el color de la portada.
- El fondo de color solo se usa en publicaciones de solo texto: sin fotos, música ni enlaces.
- El desenfoque son partículas en movimiento. Un toque las abre y revela el contenido.
- Vibración al tocar botones, al cargar publicaciones, al abrir historias, al reproducir música, al recibir un mensaje, al dar me gusta y al comentar.
- La carga del feed muestra el esqueleto de las publicaciones y de Para ti, Siguiendo y Tendencias. El me gusta rebota.
- El menú superior es glassmorphism, sin la línea de arriba, y los iconos van en círculos de vidrio. La hoja Crear deja ver el cristal en sus tarjetas.
- El sticker de una publicación se ve más grande. El desenfoque se nota en modo claro y oscuro, y las partículas se mueven.

## UNIVERSE 6.0.14 (compilación de Android 233)
- Liquid glass es cristal: el contenido se ve desenfocado detrás de la barra inferior y del menú superior, con filo de vidrio. Se quitó el brillo que recorría esas barras.
- Las pestañas Para ti, Siguiendo y Tendencias ya no llevan ese brillo. Sin seleccionar, quedan en cristal cuando liquid glass está activo.

## UNIVERSE 6.0.13 (compilación de Android 232)
- En los comentarios vuelve el me gusta anterior. Al lado va el no me gusta, que se pone rojo, y los tres puntos de más opciones.
- Al marcar contenido para adultos, Crear publicación muestra la etiqueta +18.
- Liquid glass queda transparente en toda la app: barras, botones, campos, hojas y menús, con un brillo que recorre el vidrio.
- Publicaciones, seguidores y seguidos del perfil vuelven a mostrarse con marco.

## UNIVERSE 6.0.12 (compilación de Android 231)
- El post muestra el nombre y el usuario. Si aún no sigues a esa persona, un + en el perfil permite seguirla.
- La comunidad va con «>». Los posts quedan separados por una línea más marcada.
- Se puede ocultar el texto y la imagen con un desenfoque de partículas del contenido; al tocar, vibra y se revela.
- El video del feed se reproduce en silencio cuando la publicación está a la vista.
- Entre publicaciones aparecen sugerencias para seguir. Liquid glass queda más translúcido. Los contadores del perfil van sin marco.
- Los comentarios muestran Responder, el me gusta y el no me gusta, con las respuestas unidas por una línea.
- Se pueden publicar notas temporales de 24 horas. Las respuestas solo las ve el autor.
- Crear publicación queda más limpio: se quitó «Añadir» y el botón + abre el resto de opciones.

## UNIVERSE 6.0.11 (compilación de Android 230)
- El feed ya no muestra la fila «¿Qué novedades hay?». Se publica desde Crear.
- Para ti, Siguiendo y Tendencias tienen un brillo que recorre cada pestaña.
- Los comentarios y las respuestas quedan más ordenados, y los tres puntos de más opciones quedan alineados a la derecha.

## UNIVERSE 6.0.10 (compilación de Android 229)
- Liquid glass se aplica en toda la app: barras, hojas, menús, campos, chips y grupos. Se sigue activando o apagando en Ajustes › Apariencia. En iOS viene activo; en Android, apagado.
- Un emoji en el nombre se ve con el emoji de TREVIX, en el perfil, el feed, los chats y al editar el apodo.

## UNIVERSE 6.0.9 (compilación de Android 228)
- El inicio vuelve a mostrar el feed. La línea bajo «¿Qué novedades hay?» iba suelta en la lista y dejaba la pantalla en gris.

## UNIVERSE 6.0.8 (compilación de Android 227)
- El feed sigue el ritmo de Threads: la foto y el video van más chicos, con esquinas redondeadas y alineados con el texto. Arriba aparece «¿Qué novedades hay?» para publicar.
- Se pueden publicar stickers. El sticker se ve suelto, sin marco de foto.
- Crear publicación queda más ordenado: el texto arriba y las herramientas agrupadas abajo, con GIF y sticker por separado.
- Liquid glass en barras, hojas y menús. Se activa o apaga en Ajustes › Apariencia. En iOS viene activo y se puede apagar; en Android viene apagado.

## UNIVERSE 6.0.7 (compilación de Android 226)
- **Chats, grupos y la web muestran los mensajes al entrar**: el servidor abre cada mensaje cifrado con la copia de la clave de cualquier participante de esa época, no solo con la clave vigente de quien mira. La app usa ese contenido aunque el teléfono aún no tenga la clave local. En la web se leen el texto, las fotos, los videos, las notas de voz y los GIF; para escribir en un chat cifrado se sigue usando la app.
- El historial de copias de clave (`e2ee_escrow_keys`, migración 087) conserva las claves anteriores al cambiar de clave, para seguir leyendo los mensajes de épocas viejas.
- Si ningún participante tiene guardada la clave con la que se cifró una época, esos mensajes siguen como «Mensaje no disponible» hasta que alguien que aún la tenga abra la app y la suba.
- Al abrir un chat, la app muestra primero los mensajes guardados en el teléfono y solo pide al servidor lo nuevo. Si un teléfono todavía puede abrir una época antigua, deja esa clave del chat en el servidor (migración 089) para que la web y las demás sesiones lean esos mensajes.
- **Publicaciones con el formato de carrusel**: varias fotos se deslizan y se asoma la siguiente; una nota corta de solo texto va en un marco discontinuo; la foto con música muestra el título y el artista; la publicación solo con música muestra la portada y el disco, y la letra si la canción la tiene o si el texto son varias líneas. El perfil muestra publicaciones, seguidores y siguiendo en tres tarjetas. El mismo estilo está en la web. Las acciones de TREVIX (me gusta, comentar, compartir, guardar) se mantienen.
- El artista puede añadir la letra al subir la canción (migración 088, `songs.lyrics`).
- Las publicaciones van sin marco, a ancho completo y separadas por una línea. Los comentarios y las respuestas se muestran sin burbuja, con las respuestas indentadas bajo el comentario original.

## UNIVERSE 6.0.6 (compilación de Android 224)
- **Nunca más contraseña ni PIN para los chats**: si ningún teléfono tiene la clave de la cuenta y el servidor no tiene copia (claves antiguas protegidas solo con PIN), la app crea una clave nueva sola y la sube; desde ahí todo se abre al instante en cualquier sesión. Los mensajes cifrados con la clave anterior no se pueden recuperar sin ese PIN y se muestran como «Mensaje no disponible».
- Al entrar con contraseña, una copia que aún tenía el PIN antiguo pasa a una clave nueva sin pedir el PIN.
- Sin candado ni aviso «Toca para desbloquear tus chats» / «Escribe tu contraseña una vez» en el chat.
- Las cargas simultáneas de la clave comparten una sola (evita crear dos claves a la vez).

## UNIVERSE 6.0.5 (compilación de Android 223)
- **Todos los chats se ven al instante en cualquier sesión**: el servidor guarda una copia de la clave de los chats cifrada con un secreto que solo existe en el hosting (`config/e2ee.credentials.php`, tabla `e2ee_escrow`). El primer teléfono que tenga la clave la sube; los demás la reciben al abrir la app, sin contraseña ni PIN, y los mensajes dejan de salir con el candado. Las cuentas sin clave la crean solas.
- **Notificaciones con el mensaje**: el servidor descifra el resumen («Hola», «📷 Foto», «🎤 Nota de voz»…) para el aviso, también en iPhone (antes decía «Mensaje cifrado»).
- Nota: con esta copia, el cifrado deja de ser estrictamente de extremo a extremo (el servidor podría abrir los chats con su secreto).
- Servidor: migración 086 (`e2ee_escrow`), `E2eeEscrow` (X25519 con OpenSSL, sin sodium), `GET/PUT me/keys/escrow`.

## UNIVERSE 6.0.4 (compilación de Android 222)
- **OOODAAA ADS ahora es ODA-DS** en la app y la web.
- **Editor de la foto de perfil**: antes de subirla se puede encuadrar (mover, acercar, girar; siempre cuadrada, con la guía del círculo), aplicar filtros y añadir texto, emojis y stickers. Los GIF se suben sin editar para conservar la animación.
- **Historias sugeridas**: al final de la barra aparecen historias públicas de cuentas sugeridas que aún no sigues, con la etiqueta «Sugerido».
- **Más avisos para volver a la app**: quien sigue una cuenta recibe aviso de sus publicaciones nuevas aunque no haya activado la campanita (máx. 1 cada 3 h). Las sugerencias de publicaciones, personas, grupos y comunidades pasan de 1 a 5 rondas al día en horario diurno (máx. 1 cada 5 h por persona).
- **Chats cifrados sin pedir la contraseña**: al iniciar sesión con contraseña se desbloquean solos (también si la contraseña se restableció) y con VINCRIPTAR el teléfono que autoriza envía la clave cifrada al nuevo, sin que el servidor pueda leerla. Mensajes ya no abre la pantalla de contraseña por su cuenta.
- Servidor: migración 085 (`device_link_challenges.guest_e2ee_public`, `e2ee_box`), `Story::suggestedTray`, `ProfileAlert::fire` avisa a seguidores, cron de sugerencias `0 12,15,18,21,0 * * *` (UTC).

## UNIVERSE 6.0.3 (compilación de Android 221)
- **Notificaciones con su acción**: se acabó el aviso genérico «TREVIX tiene actividad nueva para ti». La columna `notifications.type` seguía siendo ENUM (la migración 080 no se había aplicado) y los tipos nuevos se guardaban vacíos; la migración 084 la pasa a texto y recupera los 426 avisos afectados.
- **Verificado de grupo o comunidad**: el aviso muestra la foto y el nombre del grupo/comunidad y al tocarlo lo abre. El verificado de perfil abre tu perfil con la insignia.
- **Panel › Usuarios**: fotos de perfil (antes salían iniciales), insignia de verificado, seguidores, etiquetas (restringida, en eliminación, reportes) y filtros «Restringidos» / «En eliminación». La ficha tiene portada, foto, estadísticas, correo, fecha de registro y las partes restringidas.
- **Restricciones parciales que sí se aplican**: los mensajes cifrados, reenvíos, respuestas a historias y notas, abrir chats, notas, crear comunidades, unirse a grupos por enlace y los regalos de Navidad ahora respetan la restricción.
- **Panel › Verificado**: pestaña «Grupos y comunidades» con foto, miembros, descripción, quién lo pidió y botones Verificar/Rechazar.
- **Agregar seguidores** (administradores, app y web): por @usuario o cuentas activas al azar (máx. 1000).
- **Cuentas ancladas** (administradores, app y web): toda cuenta nueva las sigue automáticamente al registrarse (hasta 20).
- **OND-S ahora es OOODAAA**: nuevo nombre y logotipo (blanco en modo oscuro, azul en modo claro) en la pantalla de inicio, Ajustes y la web; OND-ADS pasa a OOODAAA ADS.
- Servidor: migración 084 (`notifications.type` VARCHAR, tabla `anchored_accounts`), `FollowerAdminService`, rutas `admin/users/{id}/followers`, `admin/users/{id}/anchor`, `admin/anchored`; `admin/entity-verification?status=`.

## UNIVERSE 6.0.2 (compilación de Android 220)
- **Chats estilo WhatsApp iOS**: con pocos mensajes la conversación empieza arriba (aviso de cifrado, fecha y mensajes seguidos) y el último mensaje ya no queda tapado por la barra de escribir.
- **Pantalla siempre encendida** mientras TREVIX está en primer plano (Android y iOS); al salir de la app vuelve a apagarse sola.
- **Eliminación de cuentas en 30 días**: al eliminar la cuenta (la persona, un moderador/administrador o el sistema) queda oculta y sin sesiones; se borra por completo a los 30 días.
- **Recuperar o apelar**: si la persona la eliminó, puede recuperarla al iniciar sesión; si la eliminó el equipo, puede enviar una apelación (también para suspensiones).
- **Verificadores**: el equipo genera un código de un solo uso (24 h) para que un verificador revise la cuenta en solo lectura durante 2 h (perfil, grupos, comunidades, mensajes no cifrados, publicaciones); cada acceso queda registrado.
- **Retención legal** (solo administradores): impide el borrado mientras exista una orden judicial u obligación legal.
- Servidor: migración 083, `AccountDeletionService`, rutas `admin/deletions`, `admin/users/{id}/delete|restore|legal-hold|review-code|review`, `admin/review/redeem`, `auth/restore`.

## UNIVERSE 6.0.1 (compilación de Android 219)
- **Aviso de cifrado arriba**: en los chats cifrados la tarjeta amarilla queda siempre al inicio de la pantalla (antes quedaba a media pantalla con pocos mensajes).
- **Botón para bajar (como WhatsApp iOS)**: al subir en una conversación aparece un círculo con flecha que lleva a los últimos mensajes.
- **Videos de cualquier duración en el chat** mientras pesen hasta 1 GB; el recorte deja elegir un tramo de hasta 5 minutos. Los de visualización única siguen hasta 128 MB. En chats cifrados, los archivos de más de 48 MB se cifran y descifran por partes de 1 MB directo en disco, sin cargarlos en memoria.
- **Notas de voz de hasta 5 minutos.**
- **Feed sin distracciones**: al bajar se ocultan la barra superior y la inferior; vuelven al subir, cerca del inicio o tras 2 segundos quieto.
- **Pestañas del feed centradas** y «Amigos» unido a «Siguiendo» (las publicaciones de amigos ya salen ahí).
- **Tirar para actualizar en toda la app**: el «#» del logo se dibuja al tirar y se anima en bucle mientras carga, en el feed, perfiles, notificaciones, explorar, mensajes, ajustes y paneles.
- **Teclado de emojis y stickers**: las pestañas quedan centradas verticalmente en la píldora.
- **Enlaces**: la tarjeta del enlace ya no aparece cuando la publicación tiene fotos o video.
- **Servidor**: videos del chat hasta 1 GB sin límite de duración, archivos cifrados hasta 1 GB y notas de voz hasta 5 minutos.

## ByCar 6.0 (compilación de Android 218)
- **Vista previa de cualquier enlace**: publicaciones (también las que llevan fotos), el editor de publicaciones y los chats muestran una tarjeta con imagen, título, descripción y sitio de cualquier enlace (Open Graph), cargada por el servidor con protección contra direcciones internas y caché de 12 horas.
- **Tirar para actualizar con la marca**: el feed y todas las listas paginadas muestran el logo de TREVIX dentro de un anillo con el degradado que se llena al tirar, vibra al armarse y gira mientras carga.
- **Feed que se adapta al formato**: las fotos se enmarcan según su proporción real (de 3:4 vertical a 1.91:1 panorámica, midiendo la imagen si el servidor no tiene sus medidas); las muy altas o muy anchas se ven completas sobre su propio fondo difuminado, sin recortes.
- **Teclado de emojis y stickers renovado**: barra de pestañas tipo píldora con indicador en degradado de marca, iconos rellenos en la pestaña activa, animación suave y vibración al cambiar.
- **Aviso de cifrado al empezar el chat (como WhatsApp)**: los chats y grupos cifrados muestran arriba una tarjeta amarilla con candado; al tocarla se abre el código de seguridad.
- **Reacción rápida predeterminada ❤️** en lugar de 🖤 (app, web y servidor). Quien ya personalizó sus reacciones las conserva.
- Se quitó la mención a Facebook en «Fondo de la publicación».
- **Servidor**: ruta `GET link-preview` (límite 400 por hora) y `LinkPreviewService`.

## ByCar 5.9 (compilación de Android 217)
- **Cifrado de chats completos con tu contraseña**: ya no hay PIN ni candados por mensaje. Al iniciar sesión con tu contraseña de TREVIX, tus chats y grupos quedan cifrados y desbloqueados en el teléfono; al cambiar la contraseña la clave se vuelve a proteger sola. Las cuentas que tenían PIN lo escriben una última vez y pasan a la contraseña. Todos los chats y grupos se cifran en cuanto todos sus miembros tienen la app.
- **Chats guardados en el teléfono (como WhatsApp)**: un archivo por chat (hasta 120 chats y 400 mensajes cada uno), incluidos los mensajes nuevos que llegan con el chat abierto y los cifrados ya descifrados; abren al instante sin volver a cargarse. Se borran al cerrar sesión.
- **Quién reaccionó**: al tocar las reacciones de un mensaje se abre la lista de personas con su emoji y pestañas por emoji; tocar la tuya la quita.
- **Emojis TREVIX en toda la app**: la fuente Twemoji va como respaldo de Inter y Space Grotesk, así que nombres, vistas previas, notificaciones, campos y cualquier texto muestran los mismos emojis.
- **Teclado de emojis mejorado**: buscador por palabras en español, inglés y portugués («sonri», «amor», «fiesta», «jaja»…) con resultados ordenados, barra de categorías con indicador de marca y estado vacío más claro.
- **Traducción de chats en tiempo real**: los mensajes de otras personas en chats y grupos se muestran en el idioma de la app, traducidos con IA en lote (los cifrados se traducen sin guardarse en el servidor). Se puede apagar en Ajustes › Apariencia › Accesibilidad › «Traducción de chats».
- **Servidor**: migración 082 (`message_translations`), rutas `POST messages/translate`, `GET messages/{id}/reactions` y `POST me/keys/password`; la traducción de publicaciones también admite portugués.

## ByCar 5.8 (compilación de Android 216)
- **Teclado de emojis que no se cierra**: al tocar un emoji se escribe y el teclado sigue abierto; arriba se ve el mensaje con botón de borrar y de enviar (como en WhatsApp).
- **Insignias y moderadores en grupos**: el creador, los administradores y los moderadores llevan su insignia junto al nombre en el chat y en la lista de miembros. Los administradores pueden nombrar moderadores, que borran mensajes de otros, quitan participantes y aceptan solicitudes.
- **Historial para los nuevos**: nuevo ajuste del grupo «Los nuevos ven los mensajes anteriores» (no disponible en grupos cifrados).
- **«Escribiendo…» con foto**: en los grupos se ven las fotos de quienes escriben junto a la burbuja de los puntos.
- **Grupos privados protegidos**: solo los administradores pueden reenviar fuera o guardar fotos; los demás solo reenvían dentro del mismo grupo (lo valida también el servidor).
- **Selección múltiple estilo WhatsApp iOS**: «Seleccionar» en el menú de un mensaje para marcar varios (videos, fotos, audios, textos) y reenviarlos, copiarlos o eliminarlos a la vez.
- **Servidor**: migración 081 (rol «moderator» y columna `history_visible`), ruta `groups/{id}/moderators/{id2}` y `typing_users` en el sondeo del chat.

## ByCar 5.7 (compilación de Android 215)
- **Reenviar videos y mensajes a grupos**: desde «Reenviar» ahora se puede enviar a grupos además de a personas; el servidor valida la membresía y copia el video.
- **Videos de hasta 5 minutos en chats y grupos** (300 s, 128 MB). Si el video es más largo, se abre el editor con el recorte listo.
- **Editor de video estilo WhatsApp iOS** antes de enviar: recortar la duración (hasta 5 min), cambiar la proporción (Original, 1:1, 4:5, 9:16, 16:9), aplicar filtros (Vívido, Cálido, Frío, B&N, Vintage, Cine, Noir, Suave, Neón) y agregar letras arrastrables con color y fondo píldora. El video editado se procesa en el teléfono y se envía ya listo.

## ByCar 5.6 (compilación de Android 214)
- **Notificaciones más frecuentes y útiles**: nuevos avisos de grupo (te añadieron, solicitud para unirse, solicitud aceptada y nombramiento como administrador), publicaciones de amigos, sugerencias de grupos públicos y contenido que te puede interesar, con iconos propios y apertura directa al tocarlos. En vivo, las notificaciones de amigos y de personas que sigues siguen llegando al instante con push.

## ByCar 5.5 (compilación de Android 213)
- **Adiós a «SQLSTATE[HY000] [2002] Operation not permitted»**: el hosting rechaza más de 20 conexiones nuevas a MySQL por segundo y el sondeo de la app llegaba a 60–130. Ahora la app consulta contadores cada 5 s (antes 3 s), la sesión cada 30 s (antes en cada vuelta), la config cada 60 s, llamadas entrantes cada 8 s (el push avisa al instante), el chat abierto cada 1,5–2,5 s (antes 1 s) y la bandeja cada 10 s; además no se encadenan consultas si la anterior sigue en curso.
- **Servidor**: conexiones MySQL persistentes por socket Unix (cada proceso PHP reutiliza la suya) y un único reintento escalonado si el hosting frena; arreglado el error de intereses («updated_at» ambiguo) y el aviso «follows_you» en perfiles y botones de seguir.

## ByCar 5.4 (compilación de Android 212)
- **APK más liviano**: las librerías nativas van comprimidas en el APK directo (descarga de ~106 MB a ~54 MB); el AAB de Google Play no cambia. Música de bienvenida en AAC (1,9 MB → 1,3 MB).
- **REGALOS DE NAVIDAD más rápido**: modelos 3D optimizados (5,2 MB → 2,3 MB de descarga única y ~150 MB → ~20 MB de memoria de video), regalos ligeros cuando el árbol tiene muchos, matrices fijas en las piezas, 30 fps en teléfonos de gama baja y vista previa con resolución limitada.
- **Servidor**: el feed web ya no hace una consulta por tarjeta para saber si es publicación navideña y la temporada se calcula una sola vez por petición.

## ByCar 5.3 (compilación de Android 211)
- **REGALOS DE NAVIDAD, nuevo diseño**: sin emojis en botones ni textos; árbol dibujado propio, paleta navideña (rojo, verde pino y dorado) y nieve en la tarjeta del feed, el acceso de «Crear» y los botones de la temporada.
- **Dejar un regalo**: vista previa 3D en vivo del regalo (papel, tamaño, textura, moño y etiqueta «Para …») que gira y se puede arrastrar; se actualiza con cada opción.
- **Crear tu árbol**: portada con estilo TREVIX, vista previa de cómo se verá la publicación, tarjetas de visibilidad y «Cómo funciona» con iconos.
- **Web**: misma limpieza de emojis y colores navideños en `xmas.php` y en la tarjeta del feed.

## ByCar 5.2 (compilación de Android 210)
- **REGALOS DE NAVIDAD** (1 dic → 1 ene, hora de Bogotá): publicación especial con árbol 3D (luces, estrella, nieve y regalos que se acumulan), «DEJAR UN REGALO» con valores de US$ 0,20 a US$ 5, color, tamaño, textura, moño y nota; varios regalos por envío con resumen antes de pagar.
- **Regalos secretos**: quien recibe solo ve cuántos tiene hasta que termina la temporada; después los abre uno a uno con animación 3D y el valor (menos la comisión) se acredita al monedero.
- **Mis regalos de Navidad**: recibidos, enviados y recuerdos de cada temporada; aviso «🎁 ¡Has recibido un regalo de Navidad!» y «🎄 ¡ES HORA DE ABRIR TUS REGALOS!».
- Los modelos 3D se descargan una sola vez al teléfono y se reutilizan sin volver a pedirlos al servidor.
- **Servidor**: migración 079 (temporadas, árboles, regalos y libro mayor), API `xmas/*`, página web `xmas.php` y panel › Navidad. Detalles en `docs/REGALOS_NAVIDAD.md`.

## ByCar 5.1 (compilación de Android 202)
- **Notas de voz**: estilo WhatsApp iOS con ondas y punto de avance (tocar o arrastrar para adelantar); velocidad 1× / 1.5× / 2× con animación de rebote, onda y degradado de marca.
- **Editor de chats**: recorte de proporción en fotos (Original, 1:1, 4:5, 16:9, 9:16) y en videos, más recorte de duración del video.
- **Música**: buscador con filtros por fuente (Todo, TREVIX, Audius, Free To Use, Sonidos) y género, búsquedas recientes y botón para limpiar; Audius disponible en publicaciones, reels, historias, perfil y notas.
- **Servidor**: corregido el error de MySQL «group_chats doesn't exist» en Notificaciones y la columna `bubble_style` de los chats.

## ByCar 5.0 (compilación de Android 201)
- **Comunidades y grupos verificados**: insignia en la app y aviso específico cuando TREVIX verifica o rechaza tu comunidad o grupo.
- **Grupos**: verificado y candado de administrador junto al nombre en los mensajes.
- **Chats**: 5 estilos de burbujas por chat, visibles para ambas cuentas.
- **Ajustes**: «Ocultar De tus comunidades» en Apariencia y accesibilidad; búsqueda de ajustes sin tildes y por varias palabras.
- **Perfil**: el nombre queda centrado en la barra al deslizar.

## ByCar 5.0 (compilación de Android 200)
- **Chats**: tocar fuera del mensaje cierra el menú; la hora ya no tapa emojis ni stickers; la cámara de la barra abre la biblioteca TREVIX (fotos, videos, cámara y grabar video).

## ByCar 5.0 (compilación de Android 199)
- **Chats estilo WhatsApp iOS**: burbujas con colita, hora y palomitas dentro (cian al leer), respuesta citada dentro de la burbuja, nombres de grupo en color.
- **Barra de mensajes**: ＋ · campo con stickers · cámara y micrófono; al escribir aparece el círculo de enviar con animación; barra translúcida.
- **Mantener pulsado**: reacciones arriba, burbuja destacada y menú contextual iOS compacto alineado al mensaje.
- **Teclado de emojis estilo iOS**: desplazamiento continuo por secciones, barra de categorías monocroma y selector de tono de piel.
- **Skeleton**: visible al abrir Chats (lista y fila de cuentas) y Notificaciones.

## ByCar 5.0 (compilación de Android 198)
- **Chats**: el 👍 de la barra se cambia por un botón animado de grabar audio (vacío) / enviar (con texto).
- **Arranque**: el logo se dibuja, espera 3 s y entra; skeleton del feed y «De tus comunidades» solo los primeros 3 s.
- **Ajustes › Apariencia y preferencias**: opción para ocultar «De tus comunidades» del inicio.
- **Perfiles**: carga con el logo que se dibuja; skeleton solo en las publicaciones.
- **Skeletons**: lista de chats, fila de personas bajo el buscador y notificaciones (no dentro de la conversación).

## ByCar 5.0 (compilación de Android 196)
- **Teclado de emojis**: diseño premium, categorías en chips, fila rápida y cuadrícula más fluida.
- **Gestos animados**: al tocar, el emoji hace saludo/onda/salto/fiesta (estilo emotes); mantener pulsado elige el gesto.
- **Emojis TREVIX**: catálogo 3998+ con restricción al teclado propio (atribución Twemoji solo en políticas).

## OND 4.5.14 (compilación de Android 195)
- **UX premium**: skeleton + shimmer en feed, comunidad, perfil, chats y notificaciones; splash con logo que se dibuja.
- **Likes**: actualización optimista + animación de corazón satisfactoria.
- **Chats**: menú de mensaje con modal borroso; avisos in-app inteligentes (LiveAlert) sin molestar en bandeja/chat.
- **404**: pantalla clara cuando el contenido ya no existe.
- **Emojis TREVIX**: catálogo (3998+) con 10 categorías; teclado propio; solo se admiten emojis del teclado TREVIX.

## OND 4.5.13 (compilación de Android 194)
- **Comunidades**: guardar configuración funciona; interruptores y opciones se seleccionan bien (TxSwitch).
- **Verificación**: el administrador principal puede solicitar verificación de comunidad o grupo desde ajustes.

## OND 4.5.12 (compilación de Android 193)
- **Modo mantenimiento**: aviso a pantalla completa sin cerrar sesión; al desactivar se envía push «TREVIX ya está disponible».
- **Sesión web**: ya no se cierra por inactividad; cookie persistente 30 días.

## OND 4.5.11 (compilación de Android 192)
- **Reels más fluidos**: cola de precarga (no se pierde el siguiente), controllers ±2, prefetch al abrir lista.
- **Búsqueda**: hub con sugerencias de amistad, lives en vivo, grupos y comunidades; diseño con tokens TREVIX.
- **Explorar**: API incluye grupos públicos sugeridos.

## OND 4.5.10 (compilación de Android 191)
- **Moderación +18 / explícito**: moderadores marcan publicaciones y perfiles; aviso una sola vez por autor al entrar al perfil o ver el post.
- **Reels**: precarga más ligera (ventana actual+siguiente, máx. 2 descargas, caché sin repetir).
- **Notificaciones**: textos de publicación nueva por tipo (reel/foto/video) y headline push más natural («Carlos publicó…»).

## OND 4.5.9 (compilación de Android 190)
- **ANR**: menos trabajo en el hilo UI (sin `existsSync` en build, poll sin setState vacío, progreso de subida con throttle).
- **OBS Ingress**: purga de cuota más corta (un solo CreateIngress tras liberar slots).

## OND 4.5.8 (compilación de Android 189)
- **Chat más fluido**: envío optimista de foto/video/voz/GIF con progreso %; el composer no se bloquea.
- **Presencia**: «escribiendo…» y «grabando audio…»; poll ~1 s con el chat abierto.
- **Recepción inmediata**: push FCM refresca el chat y la bandeja al instante.
- **Offline**: outbox durable (reenvío al volver online), más caché de chats/media, previews locales sin parpadeo.

## OND 4.5.7 (compilación de Android 188)
- **Audio de lives por bocinas**: OBS, cámara y chat de voz usan audio multimedia (no modo llamada/auricular); las llamadas sí usan el perfil de teléfono.
- **Compartir live**: `livekit-live.php` abre en web; invitados ven login/registro para mirar en vivo; con cuenta se reproduce en 16:9 con pantalla completa tipo YouTube.
- **Regalos en live**: la alerta desaparece a los 6 s si no llegan más regalos.
- **Chat del live**: solo se muestran los 3 comentarios más recientes, en burbujas compactas.

## OND 4.5.6 (compilación de Android 187)
- **OBS más fluido**: Ingress LiveKit en 720p HIGH_MOTION (~2,5 Mbps, 3 capas); guía en la app (CBR, bitrate, keyframe); la app pide la capa de video de más detalle.

## OND 4.5.5 (compilación de Android 186)
- **Inglés completo**: se cubren los textos de la app que faltaban en el diccionario EN.
- **Português**: nuevo idioma en Ajustes (y en la web); fechas/números adaptados.

## OND 4.5.4 (compilación de Android 185)
- **Comentarios con stickers**: se quita GIF; solo stickers (icono de cara) en publicación, reels y foto de perfil.
- **Música del feed**: si la silenciaste, al abrir la app o una publicación ya no vuelve a sonar.
- **Videos en historias**: antes de publicar se abre el editor de duración (recortar), con herramienta Recortar.

## OND 4.5.3 (compilación de Android 184)
- **Imagen en comentarios**: se guarda y muestra correctamente al comentar con foto (bug del flag de upload PHP).
- **Editar comentarios y mensajes cuando sea**: sin límite de tiempo; tras editar aparece la etiqueta **EDITADO**.

## OND 4.5.2 (compilación de Android 183)
- **Push de actividad fiable**: los avisos de seguidores, likes, comentarios y menciones van dentro del FCM (como los mensajes), no solo un «sync» vacío que a veces no despertaba la app.
- **Textos naturales**: p. ej. «Carlos te ha seguido», «le ha gustado tu publicación», «quiere seguirte».
- **Alertas del sistema rediseñadas**: foto del actor, resumen por tipo (Nuevo seguidor / Me gusta / Comentario…), agrupación y botón Abrir.

## OND 4.5.1 (compilación de Android 182)
- **Avisos más al día**: con la app abierta los contadores se refrescan cada 3 s; likes, comentarios, mensajes, seguidores, menciones y sugerencias siguen por FCM.
- **Live a seguidores**: al iniciar una transmisión llegan push «EN VIVO» y aviso en la bandeja (`live_started`) con acceso directo al vivo.
- **Post automático del live**: se publica `🔴 EN VIVO` en el feed al empezar y se elimina al terminar; la tarjeta incluye botón para entrar a la transmisión.
- **OBS**: ya no se cierra la sesión si falla el prepare RTMP; proveedor de ingest por defecto **LiveKit Ingress**.

## OND 4.5.0 (compilación de Android 181)
- **Optimización y fluidez**: caché de tipografías (`Tx.display` / `Tx.body`) sin recrear `GoogleFonts` en cada fotograma, arranque paralelo de preferencias, `PagedView` optimizado (`cacheExtent` y menor uso de RAM), desenfoque glass más ligero con `RepaintBoundary`, y menos reconstrucciones en Chats y Bandeja (`context.select`).
- **Tamaño de la app reducido**: exclusión de 14 extensiones nativas no usadas de Agora (~36 MB menos por ABI), minificación y recorte de recursos con R8 (`isMinifyEnabled` + `isShrinkResources`), símbolos de depuración separados (`--split-debug-info`), y compresión de audio y recursos internos (`bienvenida.mp3` y gráficos).
- **Logo oficial de IX**: nuevo emblema vectorial geométrico `IxLogo` con chispa IA y degradado de marca TREVIX, visible en el chat con IX, bandeja de mensajes, acceso rápido y Ajustes.
- **Chat con IX rediseñado**: cabecera dedicada con insignia `IA` y estado en vivo, fondo atmosférico sutil, bienvenida con accesos rápidos, chips de consulta en un toque, indicador animado «IX está pensando…» con sondeo rápido de respuesta, burbujas modernas y compositor enfocado.

## Alpha 4.3.30 (compilación de Android 180)
- Chats cifrados: cifrar y descifrar fotos y videos ocurre en segundo plano (ya no congela la app ni provoca ANR).
- Android 15+: diseño de borde a borde habilitado en toda la app.

## Alpha 4.3.29 (compilación de Android 179)
- GIF de perfil y portada: caché en disco + memoria, deduplicación y reintento automático para que carguen al instante y sin errores.
- Publicaciones con video: previsualización en pantalla completa al tocar la miniatura antes de publicar.
- Historias: recorte integrado si el video supera los 30 s, y sincronización de audio y video al agregar música y al reproducir.
- Invitar amigos: tarjeta de enlace de referido con botones directos a WhatsApp, SMS y Copiar.
- Menú Crear: nuevo icono diferenciado para Lista de reproducción.

## Alpha 4.3.28 (compilación de Android 178)
- THE BATTLE DRAGONS: tipografía del título estable (sin letras saltadas).
- Mascota: al eclosionar el huevo se descarga y guarda en el teléfono el dragón bebé (`baby-dragon.glb`); ya no queda solo el paisaje con la sombra.

## Alpha 4.3.27 (compilación de Android 177)
- Publicaciones: negrita, cursiva y viñetas se ven al instante en el texto (sin asteriscos ni caja de vista previa).
- El minijuego pasa a llamarse **THE BATTLE DRAGONS**, con emblema y tipografía nuevos.

## Alpha 4.3.26 (compilación de Android 176)
- Publicaciones: negrita, cursiva y viñetas se aplican al tocar (con vista previa); al editar se pueden añadir y quitar fotos.
- Antes de publicar un video, editor para recortar la duración (el usuario elige el tramo).
- Chats: «Vaciar» borra de verdad la conversación (caché local + info del chat); ya no reaparecen los mensajes viejos.
- Foto de perfil y portada: los GIF animados se suben sin convertirlos a JPEG y se reproducen en la app.

## Alpha 4.3.25 (compilación de Android 175)
- TREVIX DRAGON: arreglado «No se pudo cargar el juego» al volver desde el chat (el servidor local del juego se reinicia solo si el sistema lo cerró, con reintento automático y vigilancia de carga).
- Inicio del juego renovado en estilo arcade: título del juego, tarjeta de nivel con emblema, pasos del nivel y barra de XP, fichas de monedas, mejor distancia en km y partidas, botón JUGAR grande en 3D.
- Instrucciones nuevas: «Cómo jugar» resumido en el inicio y guía completa (vuelo, fuego, monedas, poderes, peligros, mundo y niveles).
- Distancias en km (HUD y resultados), resultados, pausa y carga con el mismo estilo de juego.
- Copyright © OND-STUDIOS en el juego.
- Ficha de la mascota: botón Jugar rediseñado, ya no se ve recortado.

## Alpha 4.3.24 (compilación de Android 174)
- TREVIX DRAGON: el aleteo se calcula en el procesador y ya no deforma las alas en ningún móvil (antes los brazos del ala se separaban de la membrana en GPUs con límite de textura de 4096).
- Fuego con doble toque en cualquier parte de la pantalla (el botón 🔥 sigue disponible).
- Juego más fluido: el terreno se genera por partes sin congelar fotogramas, árboles unidos en una sola pieza y dibujados solo si entran en cámara, vegetación con material más ligero, nubes en un solo lote (de ~140 a ~60-90 draw calls y ~35 % menos triángulos), shaders precompilados durante la carga, paso de tiempo suavizado, sin desenfoque en el HUD, resolución adaptativa según los FPS y WebView en composición híbrida en Android.

## Alpha 4.3.23 (compilación de Android 173)
- TREVIX DRAGON renovado: nuevo dragón de juego (dragón occidental) que bate las alas sin deformarse, centrado y mirando al frente; la mascota no cambia.
- Mundo nuevo: valle con río y montañas boscosas, sol, ciclo día → atardecer → noche con luna, estrellas y estrellas fugaces, nubes tipo cúmulo en capas y cuatro estaciones (primavera, verano, otoño, invierno) con árboles, pétalos, hojas y nieve.
- Más objetos (3dassets.dev, CC0): globos aerostáticos, islas flotantes con árboles y decoración de temporada, picos boscosos, gemas, cofres del tesoro y poderes con modelo 3D.
- Enemigos que atacan: águilas y pterodáctilos en picada, abejas que lanzan aguijones, guivernos que escupen fuego, escarabajos que embisten, murciélagos de noche y dinosaurios titanes que lanzan rocas desde islas; tormentas con rayos con aviso previo.
- Botón 🔥 para lanzar fuego (derriba enemigos y proyectiles), combos de monedas, cadenas de aros perfectas.
- Barra de nivel en vivo durante la partida; al salir o terminar desde la pausa los puntos se guardan; resultados con derribados y tiempo.
- Servidor: lista de modelos del juego v2 (PetGameService).

## Alpha 4.3.22 (compilación de Android 172)
- Nuevo minijuego oficial **TREVIX DRAGON**: vuelo 3D infinito con el dragón bebé (esquiva nubes, islas, montañas, arcos, aros, tormentas; recoge monedas y poderes Imán/Escudo/Impulso/Multiplicador/Energía; criaturas voladoras e insectos gigantes con dificultad progresiva).
- Niveles del dragón (principiante a legendario) según puntos acumulados, récord personal y pantalla de resultados. Acceso desde la ficha de la mascota.
- Los modelos 3D se descargan una vez a una carpeta del teléfono y el juego funciona sin conexión; las partidas sin red se envían al volver.
- Servidor: tablas pet_game_profiles/pet_game_runs (migración 074), rutas pet-game, pet-game/assets, pet-game/runs.

## Alpha 4.3.21 (compilación de Android 171)
- Mascota: la X de la barra «Un emote para la mascota» la quita para siempre.
- Llamadas (Android): aviso con estilo de llamada del sistema (foto, Contestar/Rechazar), pantalla completa sobre el bloqueo con la pantalla encendida y «Contestar» desde el aviso contesta sola.
- Llamada en curso: aviso fijo con «Colgar» y servicio en primer plano; el chevron minimiza TREVIX sin colgar para usar el teléfono.
- Barra de la llamada: se quitó el botón de videollamada.
- Se cierra la pantalla de llamada entrante si quien llama cuelga antes de contestar.

## Alpha 4.3.20 (compilación de Android 170)
- Recursos locales: pósters, fondos y modelos 3D de todos los emotes se guardan en la carpeta del dispositivo en segundo plano y se usan sin internet.
- Catálogo de emotes: se lee primero del disco y se actualiza una vez por sesión (arregla pósters que no aparecían por catálogo viejo en caché).

## Alpha 4.3.19 (compilación de Android 169)
- Emotes de mascota: en el teclado, el chat y la hoja de movimiento ahora se ve una imagen con fondo alusivo a cada emote (ya no emojis); 3D en vivo sobre la escena temática.
- Teclado: rejilla de 3 columnas con póster, nombre sobre velo, insignias Gratis/Navidad y candado con precio.
- Chat: tarjeta del emote más grande con nombre superpuesto y botón de repetir.
- Mascota: escena de fondo (noche con luna y colinas) tras el huevo/dragón, sin emoji.

## Alpha 4.3.18 (compilación de Android 168)
- Racha: ×días solo tras eclosionar (≥3 días / baby); antes solo 🔥 (huevo incubando).
- Bandeja: llama visible junto al nombre en chats con mascota activa.

## Alpha 4.3.17 (compilación de Android 167)
- Bandeja: fueguito + días de racha junto a la hora en cada chat con mascota.
- Racha: se apaga a las 00:00 del país de quien inició la mascota; se enciende de nuevo cuando ambos escriben ese día. Si se salta un día, vuelve a 0.

## Alpha 4.3.16 (compilación de Android 166)
- Fuego: ya no se dispara al abrir el chat (solo al subir racha o eclosionar).
- Mascota y emotes 3D restaurados en burbuja/mensajes (con CSS transparente del WebView).

## Alpha 4.3.15 (compilación de Android 165)
- Mascota/emotes: sin mancha blanca del WebView (CSS transparente, sin blur sobre 3D, burbuja solo con poster).
- Fuego Lottie al reentrar a un chat con racha activa; overlay de emote más legible.
- Bandeja: filtro **Rachas** + franja «Rachas activas» (también con 0 días si la mascota está activa).

## Alpha 4.3.14 (compilación de Android 164)
- Mascota: avisos push cada 6 h (opción en la hoja) sugiriendo mensaje, emote, Story, comentario o post; tips visibles con mascota activa.
- Rendimiento: rejilla de emotes sin WebViews; menos precarga de GLB (3D solo al elegir movimiento / overlay / burbuja).

## Alpha 4.3.13 (compilación de Android 163)
- Emotes: elegir movimiento al enviar (saludo, paseo, baile, acción, correr, reacción) según clips del GLB; se reproduce en burbuja y overlay.

## Alpha 4.3.12 (compilación de Android 162)
- Emotes: modelo 3D animado (`autoPlay`) en rejilla **Mascota**, burbuja de chat y overlay (ya no emoji estático).

## Alpha 4.3.11 (compilación de Android 161)
- Fix envío emotes: rate limit `pet_emote_send` en servidor (evitaba error interno).
- Emotes/mascota: GLB en disco (`pet_emotes/`), catálogo `catalog.json`; sin WebViews en la rejilla (mascota vuelve a cargar).

## Alpha 4.3.10 (compilación de Android 160)
- Emotes: miniaturas con emoji + modelo 3D al descargar (ya no cubo genérico); fix servidor `messages.context` para envío.
- Patch migración 072 `pet_emote` en API.

## Alpha 4.3.9 (compilación de Android 159)
- Emotes 3D Gobkit en pestaña **Mascota**: catálogo 38 modelos, 5 gratis, resto desbloqueo único US$ 0,50; staff ilimitado; overlay animado al enviar/recibir; sección **Navidad** en diciembre.
- Mascota: poster instantáneo (🥚/🐉) con cross-fade al GLB; precarga en bandeja de chats.

## Alpha 4.3.8 (compilación de Android 158)
- Mascota: toque en la burbuja abre «Tu mascota» (WebView ya no bloquea); GLB en caché al reabrir chat; insignias y hoja rediseñadas.

## Alpha 4.3.7 (compilación de Android 157)
- Mascota: huevo/dragón 3D real (GLB) con arrastre fluido; hoja «Tu mascota» rediseñada e interactiva; fuego morado Lottie al subir racha; 🔥×N junto al nombre en chat y bandeja (estilo TikTok); eclosión a los 3 días.

## Alpha 4.3.6 (compilación de Android 156)
- Mascota: burbuja flotante arrastrable (sin WebView «Página web»); assets se descargan al invitar/aceptar; se quitó `model_viewer_plus` del APK.

## Alpha 4.3.5 (compilación de Android 155)
- Notificaciones: carga al abrir la pestaña (ya no se queda en «Cargando…»); precarga en segundo plano; listado del servidor más rápido + índice `(user_id, id)`.

## Alpha 4.3.4 (compilación de Android 154)
- Notificaciones: el swipe ya no bloquea los toques de **Más** / **Eliminar** (menú y borrado vuelven a responder).

## Alpha 4.3.3 (compilación de Android 153)
- Mascota: invitación al escribirse / abrir el chat; teclado con pestaña **Mascota** (invitar, racha, emotes).
- Teclado: emojis sin rayas (fuente del sistema); pestañas **Stickers**, **Favoritos** y búsqueda.

## Alpha 4.3.2 (compilación de Android 152)
- Chat: corregido error interno al abrir conversaciones (MessageService roto por mascotas).
- Notificaciones: swipe opaco con **Más** / **Eliminar**; menú **No me interesa** y **Desactivar notificaciones**; API delete/mute/not-interested; listado más rápido.

## Alpha 4.3.1 (compilación de Android 151)
- Notificaciones: menú **⋯** solo al deslizar la fila hacia la izquierda (sin ⋮ fijo en la fila).

## Alpha 4.3.0 (compilación de Android 150)
- **Rachas con mascota** en chats directos (estilo TikTok): invitación «¿Quieres criar una mascota conmigo?», huevo 3D, racha con fuego, eclosión a dragón bebé a los 3 días, misiones de crecimiento, nombre y ocultar en ajustes del chat.
- Modelos **GLB** y animación **Lottie** se descargan del servidor (no van en el APK).

## Alpha 4.2.9 (compilación de Android 149)
- Notificaciones: deslizar para **Eliminar** o **Más opciones**; menú **No me importa** y **Desactivar** (campana del perfil).
- Bandeja agrupada **Hoy**, **Ayer**, **Últimos 7 días** y **Anteriores** (app y web).

## Alpha 4.2.8 (compilación de Android 148)
- Corrección: al enviar un regalo por chat ya no se crea un mensaje falso del destinatario.
- Banner de agradecimiento centrado, con animación y copy más claro.

## Alpha 4.2.7 (compilación de Android 147)
- Regalos visibles en comentarios de posts/reels (imagen, nombre, costo) y agradecimiento automático.
- Banner animado al enviar/recibir regalos; mensajes de chat con precio + burbuja de gracias.
- Ads en Stories cada 8 historias (bandeja + visor).
- Reels: ventana de controladores más corta (±1) y prefetch ajustado.

## Alpha 4.2.6 (compilación de Android 146)

### App
- **Panel del equipo:** edición completa de canciones; secciones nativas (apelaciones, soporte, ads, regalos, push, early access); comunidades verify/warn.
- **Hotfix:** motivo al retirar TREVIX; portada para publicar en biblioteca; push no bloquea la pantalla si falla el historial.

### Servidor
- API admin gifts/ads/push/appeals/support (fix `use Input` duplicado que provocaba 500).
- Cola «sin título» independiente de `library_hidden`; biblioteca pública sigue exigiendo título + portada; restore 067 de 51 sonidos.

## Alpha 4.2.5 (compilación de Android 143)

### App
- **Música / moderación:** quitar de biblioteca sin cortar reels; sin aviso al retirar sonidos de reel; motivo obligatorio en canciones TREVIX.

### Servidor
- Columna `library_hidden`: ocultar en biblioteca manteniendo reproducción en usos existentes.

## Alpha 4.2.4 (compilación de Android 142)

### App
- **Panel del equipo**: hero con marca, accesos rápidos a reportes/música, OAuth nativo, monedero con solicitudes de colaborador.
- **Moderación música**: pestaña inicial configurable, contador de sonidos sin título en el resumen.

### Servidor / web admin
- **Música**: editar título, artista, feat. y portada desde `admin/music.php`; badge de música incluye pendientes + sin título.

## Alpha 4.2.3 (compilación de Android 141)

### App
- **Tamaño Android**: APK principal **arm64** (split por ABI, sin x86_64); AAB solo ARM. Menor peso que el APK universal 4.2.2 sin quitar llamadas, live ni OBS.
- **Fluidez**: caché de imágenes en red con `memCacheWidth`/`memCacheHeight` y tope de memoria del `ImageCache` global.

## Alpha 4.2.2 (compilación de Android 140)

### App
- **Estado de actividad**: vuelve a mostrarse en bandeja y chat cuando ambos tienen la opción activa (confía en `online` del servidor + `last_seen_at` en poll).

### Servidor
- Poll de mensajes con `last_seen_at`; `me/presence` online renueva presencia; perfil respeta visibilidad recíproca.

## Alpha 4.2.1 (compilación de Android 139)

### App y servidor
- **Actividad desactivada**: no se actualiza `last_seen`, no se ve «en línea» ni la franja de activos.
- **Varias cuentas**: solo la cuenta activa marca presencia; consultas con otro token van en segundo plano.

## Alpha 4.2.0 (compilación de Android 138 · iOS misma rama `mobile/`)

### App
- **Chats**: quién leyó el mensaje con **foto de perfil** (bandeja y chat), no el icono de verificado.
- **Reels**: más precarga de video, ventana `near` ampliada y `RepaintBoundary` por página.
- **Fluidez**: caché de scroll en bandeja de chats.

## Alpha 4.1.9 (compilación de Android 137 · iOS misma rama `mobile/`)

### App (iOS y Android)
- **Chats**: apertura casi instantánea (precarga/caché + cabecera desde la bandeja); presencia «activo» más fiable (ventana 75 s + `last_seen_at`).
- **Bandeja**: confirmación de lectura del último mensaje propio (enviado / entregado / leído).
- **Visualización única**: animación de apertura al mostrar foto o video.
- **Buscar en el chat**: coincidencias sin distinguir mayúsculas, hasta 80 resultados, filtro «Solo míos».

### Servidor
- Bandeja con `partner_last_read_id`, `partner_last_delivered_id`, `last_message_id` / `last_message_mine`.
- Búsqueda de mensajes con `INSTR(LOWER(body))`; poll de mensajes incluye `last_seen_at`.

## Alpha 4.1.8 (compilación de Android 136 · iOS misma rama `mobile/`)

### App (iOS y Android — Flutter compartido)
- **Chats**: diseño tipo iOS (burbujas, fondos, reacciones animadas, bandeja, notas de voz/video).
- **Lives y llamadas**: LiveKit (OBS, overlay, fin de live), Agora/Trevix Stream (modo estudio).
- **Verificado**, enlaces `ref`, compartir, comunidades y ajustes alineados con 4.1.7+.
- **Publicación**: al publicar reel, vuelve al feed sin pasar otra vez por el editor de video.

### Compilación 136
- **Verificado**: 500 seguidores, 100 «Me gusta» de promedio, 30 registros con enlace de invitación, sin advertencias en 30 días; vía de pago 24 USD / 12 meses desde el monedero (advertencias obligatorias).
- Enlaces de invitación con `ref` en registro e invitar contactos.

### Servidor
- Migración 062, `VerificationService`, IX: conocimiento de verificado actualizado.

## Alpha 4.1.7 (compilación de Android 135)

### Compilación 135
- **IX**: base de conocimiento con políticas y privacidad; enlace «Chat con IX» en Ajustes.
- Servidor: `IxKnowledge`, `ix-politicas.md`, modelos Gemini 3.5 Flash-Lite por defecto.

### Producción (nov 2026)
- **IX**: cuenta @soport activa, respuestas y bienvenida ON.
- **Llamadas / Stream**: PHP y FCM desplegados.
- **Gemini**: clave en servidor; si la API responde 403 «free tier not available», crear clave nueva en [AI Studio](https://aistudio.google.com/api-keys) y actualizar `config/local.php` → `app.ix.api_key`. Sin IA, IX usa bienvenida fija y aviso al equipo.

## Alpha 4.1.6 (compilación de Android 134)

### Compilación 134
- **Llamadas entrantes**: en Android, FCM solo datos + notificación a pantalla completa encima de otras apps; permiso de pantalla completa (Android 14+).
- **Llamada perdida**: aviso «Llamada perdida» en el chat 1:1 con icono de llamada perdida.

## Alpha 4.1.5 (compilación de Android 133)

### Compilación 133
- **Llamadas**: botón teléfono solo en chat 1:1 (quitado del perfil).
- **Live cámara + chat de voz**: estudio respeta `modes` del servidor; permiso micrófono antes de iniciar; host voz publica audio sin intentar cámara.

## Alpha 4.1.4 (compilación de Android 132)

### Compilación 132
- **Llamadas de audio 1:1**: teléfono en chat y perfil; helper `startAudioCallToUser`; entrante/saliente sin cambios de API.

## Alpha 4.1.3 (compilación de Android 131)

### Compilación 131
- **OBS Agora**: sala LiveKit en paralelo (señalización/chat); vista previa host con UID distinto al RTMP; vídeo enlazado al `host_uid`.

## Alpha 4.1.2 (compilación de Android 130)

### Compilación 130
- **OBS Agora**: RTMP vía Media Gateway; espectadores con `agora_rtc_engine` cuando `join.playback` viene del servidor.
- Fallback API `trevix-stream` → `livekit` en 404.

## Alpha 4.1 (compilación de Android 128)

### Compilación 128
- **Servidor (nov 2025)**: API `trevix-stream` en producción; OBS limpia ingress huérfanos en LiveKit antes de crear RTMP.
- **Trevix Stream**: producto unificado (API `trevix-stream`, estudio `StreamStudioScreen`).
- Modos: cámara, chat de voz en vivo, OBS y llamadas bajo la misma marca.
- App usa `trevix-stream/studio/obs/prepare` y `live/start` (livekit legacy sigue en servidor).

## Alpha 4.0.1 (compilación de Android 127)

### Compilación 127
- LIVE config: botones y modos con **degradado de marca** (sin naranja/amarillo en la UI).
- Chat de voz en vivo: vista previa con anillo de marca y plazas para invitados.
- OBS: sala RTMP **fija por host** + limpieza de Ingress (evita «ingress minutes exceeded»).

## Alpha 4.0 (compilación de Android 126)

### Compilación 126
- Pantalla **Configurar LIVE** renovada (cristal TREVIX, modo Voz/Cámara/OBS, CTA rojo–naranja).
- Ajustes del LIVE, OBS y resumen post-live con tokens `Tx` (misma lógica LiveKit/API).

## Alpha 3.9.22 (compilación de Android 125)

### Compilación 125
- Reels: reproducción por streaming con caché/prefetch (menos espera al deslizar, vecinos ±2 con póster).

## Alpha 3.9.22 (compilación de Android 124)

### Compilación 124
- Enlaces de compartir (`treviix.app/...`) abren el contenido en la app; reels y listas de reels enlazadas correctamente.
- Enviar enlaces (perfil, comunidad, etc.) por mensaje; en la web, descarga de la app si no está instalada.

## Alpha 3.9.21 (compilación de Android 123)

### Compilación 123
- Burbujas enviadas con tinte del **estilo del chat** (synthwave, sunset, etc.) y texto con contraste automático.
- Fondo **predeterminado** elegante (degradado lavanda + estrellas) y barra de escritura semitransparente sobre fondos.

## Alpha 3.9.20 (compilación de Android 122)

### Compilación 122
- Chat modo claro + wallpaper: texto oscuro en burbujas blancas, verde enviado iOS (#D9FDD3), pastilla de fecha legible.
- Separadores de fecha en 12 h (p. ej. «26 nov 2026 · 10:37 p. m.»).

## Alpha 3.9.19 (compilación de Android 121)

### Compilación 121
- Chat modo claro: texto legible en burbujas (no blanco sobre blanco) y verde enviado tipo iOS.
- Fechas del chat con hora 12 h (AM/PM) en los separadores, no 24 h.

## Alpha 3.9.18 (compilación de Android 120)

### Compilación 120
- Chats estilo WhatsApp iOS: burbujas sólidas, sombras, hora 12 h (AM/PM), animación al enviar y emojis animados.
- Editar mensajes de texto propios (15 min); favoritos de stickers al abrir el selector; API `PATCH /messages/{id}`.

## Alpha 3.9.17 (compilación de Android 119)

### Compilación 119
- Chats: bandeja con tarjetas, contador de no leídos, hora aparte, atajos «Nuevo mensaje» y «Nuevo grupo».
- Conversación: hora en burbujas, compositor elevado, enviar con botón degradado, lista más fluida.

## Alpha 3.9.16 (compilación de Android 118)

### Compilación 118
- LIVE: botón «Listo» en resumen al finalizar (degradado visible, no blanco vacío).
- Chats: envío optimista también en conversaciones nuevas, sondeo más rápido, burbujas y campo de mensaje refinados.

## Alpha 3.9.15 (compilación de Android 116)

### Compilación 117
- Perfil/portada: subida por bytes (arregla «error inesperado» en iOS) y GIF desde galería.

### Compilación 116
- Perfil: foto y portada aceptan GIF animado (galería sin recomprimir; servidor conserva el archivo).

## Alpha 3.9.14 (compilación de Android 115)

### Compilación 115
- Reels: etiqueta LIVE en galería (modo varias fotos), Live Photos iOS/Android, menos cierres al elegir media y al crear reel de fotos.

## Alpha 3.9.13 (compilación de Android 114)

### Compilación 114
- Offline: entra al inicio con sesión guardada (no pantalla «No pudimos conectar»); bandeja y chats con caché en disco; franja «Offline» sobre la app.

## Alpha 3.9.12 (compilación de Android 113)

### Compilación 113
- Chats: caché en memoria al reentrar (sin recargar todo si ya se cargó).
- Modo **Offline**: aviso global; sesión y chats ya vistos siguen usables.
- Fondos nuevos (Costa neón, Estadio, Orgullo al cielo, Corazones violeta, Azotea) + 5 temas de burbujas.

## Alpha 3.9.11 (compilación de Android 112)

### Compilación 112
- Fix crítico: avisos push **sync** otra vez (activity_sync no interrumpe el handler FCM; hilo principal).

## Alpha 3.9.10 (compilación de Android 111)

### Compilación 111
- Historias **Patrocinador**: anillo ámbar, miniatura y etiqueta superior (distinto de historias normales).
- **+18**: obligatoria foto o video al publicar (app + API).
- Punto de notificaciones del menú: se actualiza al llegar el push (`activity_sync`), sondeo cada 8 s.

## Alpha 3.9.9 (compilación de Android 110)

### Compilación 110
- Feed: «nuevas» por **`after` = máximo id ya cargado** (+ exclusión `loaded`), sin avisos fantasmas por fecha en feeds ordenados.

## Alpha 3.9.8 (compilación de Android 109)

### Compilación 109
- Feed: contador «nuevas» solo desde el **último refresco** (`since` = ahora al cargar); API sin modo legacy `after`.

## Alpha 3.9.7 (compilación de Android 108)

### Compilación 108
- Feed: **«publicaciones nuevas»** solo si se **publicaron después** de la última referencia del feed (`since` + ids cargados), no por id alto en «Para ti».

## Alpha 3.9.6 (compilación de Android 107)

### Compilación 107
- Feed: el aviso **«N publicaciones nuevas»** solo con publicaciones que faltan en la lista (sin conteo ciego); la API ignora ids ya cargados.

## Alpha 3.9.5 (compilación de Android 106)

### Compilación 106
- **Reels · fotos LIVE** (como historias): galería detecta Live/Motion Photo, modos **foto animada**, **bucle** y **estática**; sin Ken Burns artificial.

## Alpha 3.9.4 (compilación de Android 105)

### Compilación 105
- **Reels · fotos en movimiento:** estilo TikTok (automático, zoom, deslizar, recorrido), efectos de viñeta/grano/corazones… al exportar. Galería abre en «Fotos» por defecto.

## Alpha 3.9.3 (compilación de Android 104)

### Compilación 104
- Feed: el aviso **«publicaciones nuevas»** solo si hay publicaciones que aún no están en la lista; al tocarlo se insertan arriba (sin reshuffle vacío en «Para ti»).

## Alpha 3.9.2 (compilación de Android 103)

### Compilación 103
- Avisos **sugerencias de amistad y comunidades** (push + bandeja), con pausas para no saturar.
- Ajustes: interruptor **Sugerencias de amistad y comunidades** (`notify_suggestions`).

## Alpha 3.9.1 (compilación de Android 102)

### Compilación 102
- OND-ADS **publicación promocionada**: etiqueta Patrocinador en la propia tarjeta en feed, perfil, comunidades y reels (sin duplicar).

## Alpha 3.9.0 (compilación de Android 101)

### Compilación 101
- OND-ADS visibles: etiqueta **Patrocinador** en publicación, historias y reels.
- Botones de acción con CTA correcto (dominio, correo, teléfono o @usuario); hoja en historias con vista previa.
- Publicación promocionada (`kind=post`): la misma tarjeta lleva **Patrocinador** en feed, perfil, comunidades y reels (sin duplicar el post).

## Alpha 3.8.9 (compilación de Android 100)

### Compilación 100
- **Monedero infinito (administradores)**: modo demostración para OND-ADS, regalos, suscripciones y tarifa de colaborador sin descontar saldo real ni acreditar a terceros.
- `GET /me` incluye `wallet_infinite`; el monedero y Regalos muestran **∞** y texto de demostración.
- Panel: ajuste `wallet_infinite_admin` (activar/desactivar).
- Corrige clic en anuncio **suscribirse** (`profile`) en reels patrocinados.

## Alpha 3.8.8 (compilación de Android 99)

### Compilación 99
- Ajustes **OND-ADS**: sin interruptores por zona (feed, perfiles, historias, reels y comunidades siempre activos).
- Guía de **acciones del botón** al crear anuncio: visitar, comprar, contactar (`mailto:`/`tel:`), **suscribirse** (`@usuario`), registrarse.
- Anuncio libre: campos según la acción; zonas fijas en todas las superficies.

## Alpha 3.8.6 (compilación de Android 98)

### Compilación 98
- Corrige **error 500** en el feed (consulta de preferencias OND-ADS en el servidor).
- Carril **De tus comunidades**: tarjetas compactas con comunidad, miniatura y vista previa.

## Alpha 3.8.5 (compilación de Android 97)

### Compilación 97
- **OND-ADS** en feed, perfiles, barra de historias, reels y comunidades (tarjetas nativas con etiqueta discreta).
- Crear anuncios por tipo: app, sitio web, producto/venta o video; elegir superficies.
- Ajustes → Pagos → **OND-ADS**: preferencias por zona y acceso al monedero.

## Alpha 3.8.4 (compilaciones de Android 94)

### Compilación 96
- Comunidades **Ventas**: compositor solo producto (fotos, título, descripción, categoría, precio, contacto, ubicación GPS).
- Sin fondos de color, formato de texto, +18, video, GIF, música, encuestas ni eventos.

### Compilación 95
- Corrige pantalla gris en **Inicio** y **Comunidades** (hijos del scroll debían ser siempre `Sliver`).

### Compilación 94
- Comunidades **Club** y **Ventas**: tipo al crear, hubs (cerca, recomendadas, populares), catálogo de productos en ventas.
- Feed **Recomendado para ti**; traducción IX en comentarios de publicaciones y reels.
- Publicar producto (foto, precio, categoría, contacto WhatsApp / mensaje / teléfono); tarjeta comercial en el feed.

## Alpha 3.8.3 (compilaciones de Android 93)

### Compilación 93
- Notificaciones: me gusta en **notas** y reacciones en **historias** en la bandeja; iconos para comment_like y menciones.
- Fluidez: contadores cada 12 s, sin rebuild del feed entero; la pestaña Notificaciones se actualiza al llegar avisos.

## Alpha 3.8.2 (compilaciones de Android 92)

### Compilación 92
- Live: animación de regalo mejorada (entrada, pulso de marca, chispas; tamaño compacto).

## Alpha 3.8.1 (compilaciones de Android 91)

### Compilación 91
- Lives: insignia **verificado** en comentarios (misma que el resto de la app).
- Regalos en live: texto con quien **envía** el regalo; animación más pequeña, sin brillo amarillo.
- Chat de voz: solo anfitrión e invitados en micrófono (fotos de perfil reales); espectadores ocultos.
- Al terminar el live (host sale): espectadores ven **Live finalizado**.

## Alpha 3.8 (compilaciones de Android 90)

### Compilación 90
- Live OBS: vídeo en **16:9** centrado (letterbox), igual que la señal 1280×720; la cámara sigue a pantalla completa.

## Alpha 3.7 (compilaciones de Android 89)

### Compilación 89
- OBS: copiar/mostrar clave RTMP; vídeo/audio solo desde OBS; live 720p (1280×720).
- Overlays OBS: `live-obs-comments.php` y `live-obs-gifts.php` con feed propio; texto «X te regaló 1 …».

## Alpha 3.6 (compilaciones de Android 88)

### Compilación 88
- OBS: transcodificación RTMP corregida (LiveKit); servidor y clave visibles al elegir modo OBS; URL de overlay para comentarios/regalos en Browser Source.

## Alpha 3.5 (compilaciones de Android 87)

### Compilación 87
- LIVE por **OBS Studio**: modo OBS en configuración del live, RTMP Ingress (servidor + clave) y misma sala/overlay que la cámara.
- Requiere **Ingress** activado en LiveKit y migración `054`.

## Alpha 3.4 (compilaciones de Android 86)

### Compilación 86
- Fondos de chat renovados: Corazones, Estrellas y Burbujas con patrones dibujados (más suaves).
- Nuevo fondo **Orgullo** (arcoíris + corazones).
- Catálogo alineado con el servidor (sin Caramelo; verán la lista nueva al actualizar).

## Alpha 3.3 (compilaciones de Android 85)

### Compilación 85
- Chat: animaciones de reacciones y emojis (explosión al reaccionar, pastilla con rebote, mensajes solo emoji).
- Fondos de chat: Champán, Terciopelo, Perla y Duna (salen Caramelo, Corazones, Estrellas y Burbujas).

## Alpha 3.2 (compilaciones de Android 84)

### Compilación 84
- Reels: menos datos al deslizar (prefetch del siguiente, sin descarga doble, menos players en memoria).
- Biblioteca de sonidos: no listan los «Sonido original» sin nombre (sí en el reel y si el autor les pone título).

## Alpha 3.1 (compilaciones de Android 83)

### Compilación 83
- Entrega agrupada: listas con portada, compositor de listas, «Ver más» en textos largos, fondos de color en publicaciones (estilo Facebook).

### Incluye (desde 3.0.19)
- Fondos de color en publicaciones de solo texto: 15 degradados, texto centrado.
- Listas de reproducción: portada, diseño «Nueva lista», agregar al publicar reel.
- «Ver más» / «Ver menos» en publicaciones largas del feed.

## Alpha 3.0.21 (compilaciones de Android 82)

### Compilación 82
- Fondos de color en publicaciones de solo texto (estilo Facebook): 15 degradados, texto centrado en feed y compositor.
- Web y API: fondos también en formato «publicación» (no solo hilos).

## Alpha 3.0.20 (compilaciones de Android 81)

### Compilación 81
- Listas: portada obligatoria al crear, cambiar portada y diseño de «Nueva lista».
- Compositor: listas antes de publicar y hoja «¿Agregar a una lista?» después.
- Listas solo en la pestaña del perfil (sin carrusel en la cabecera).
- API + migración 053: `cover_path` / `cover_custom` en playlists.

## Alpha 3.0.19 (compilaciones de Android 80)

### Compilación 80
- Publicaciones largas: «Ver más» / «Ver menos» en el feed.
- Compositor de reel: agregar a listas de reproducción al publicar.
- Perfil de creador: carrusel de listas de reproducción y pestaña renombrada; compartir lista.

## Alpha 3.0.18 (compilaciones de Android 79)

### Compilación 79
- LIVE cámara: libera la vista previa antes de conectar LiveKit; la UI no queda cargando si tarda la cámara WebRTC.

## Alpha 3.0.17 (compilaciones de Android 78)

### Compilación 78
- Notificaciones: texto «Marcar como Leido» en lugar de icono.
- LIVE chat de voz: ondas alrededor del avatar cuando habla.
- Perfil propio: botones circulares (live, ajustes, más) estilo claro sobre portada.

## Alpha 3.0.16 (compilaciones de Android 77)

### Compilación 77
- LIVE chat de voz: rejilla minimalista, avatares pequeños y centrados.
- Crear live solo cuentas Stream (refuerzo en app).
- Feed: animación al pulsar «publicaciones nuevas».
- Notificaciones: icono «marcar todo como leído» renovado.

## Alpha 3.0.15 (compilaciones de Android 76)

### Compilación 76
- LIVE chat de voz: diseño premium, invitar desde lista de espectadores (máx. 8 en micrófono), comentarios con avatar y fecha.
- Ajustes del live: toggle +18, advertencia antes de entrar; lives +18 ocultos a menores.
- Dock «Comentar»; se quitó «Comunidad» del live.

### Servidor (migración 052)
- `live_sessions.is_adult`, tabla `live_session_audience`, `GET livekit/sessions/{id}/viewers`.

## Alpha 3.0.14 (compilaciones de Android 75)

### Servidor / Para ti
- Refresco con `refresh=1` y semilla nueva: orden más aleatorio; lo propio no se fija arriba (solo al publicar en la app).
- Más peso a publicaciones con pocos likes/visualizaciones; afinidad por hashtags de tus likes.

## Alpha 3.0.13 (compilaciones de Android 74)

### Compilación 74
- Eliminadas las videollamadas 1:1; solo llamadas de audio (chat + sala conectada).

## Alpha 3.0.12 (compilaciones de Android 73)

### Compilación 73
- Llamada conectada: UI audio/vídeo estilo WhatsApp (fondo, PiP, dock); colgar cierra en ambos dispositivos.

## Alpha 3.0.11 (compilaciones de Android 72)

### Compilación 72
- Llamadas: suena ~1 minuto antes de «no contestada»; UI entrante/saliente estilo Messenger (fondo difuminado, dock).

## Alpha 3.0.10 (compilaciones de Android 71)

### Compilación 71
- Llamadas: notificación FCM mejorada, iOS reenvía datos completos; pantalla saliente (evita cierre en iPhone).
- LIVE: doble toque = like, animación de regalos, @menciones en chat; aviso a seguidores y miembros de comunidades.

## Alpha 3.0.9 (compilaciones de Android 70)

### Compilación 70
- Sala LIVE estilo TikTok: cabecera compacta, chat lateral, dock de iconos y aviso al host.
- Resumen del LIVE a pantalla completa (felicitaciones, estadísticas y tarjetas).
- Reels más fluidos: reproduce por red sin esperar descarga completa, prefetch ±2 videos y menos trabajo por frame.

## Alpha 3.0.8 (compilaciones de Android 69)

### Compilación 69
- Corregido contestar llamadas: el servidor ya no marca como «perdida» al instante (hora `NOW()` vs `UTC_TIMESTAMP()`).
- Aceptar reintenta si la llamada ya está `active`; pantalla de preparación LIVE estilo TikTok (cámara/voz + panel inferior).

## Alpha 3.0.7 (compilaciones de Android 68)

### Compilación 68
- LIVE solo para creadores categoría **Stream** (botón en perfil propio con `isStreamer`).
- Banners al elegir categoría de creador: Stream, Influencer, Blogger, Otro (además de músico y desarrollador).
- Diseño renovado: preparación del live y barra superior/inferior en la sala.
- Llamadas: Contestar/Rechazar en la notificación Android, tono en segundo plano, UI inmediata desde FCM y sonido iOS personalizado.

## Alpha 3.0.6 (compilaciones de Android 67)

### Compilación 67
- Llamadas estilo Messenger: tono en bucle al entrar, Contestar/Rechazar; canal Android `trevix_llamadas_tono`.
- Lives fuera de Para ti: se ven en Stories (anillo rojo + VIVO), perfil y bloque «En vivo» en Explorar (swipe vertical).
- Solo Creador › Stream puede emitir; setup pre-aire (título, descripción, #, categoría, portada, cámara / chat de voz).
- Overlay live: regalos, quién se une, espectadores, compartir, reportar, responder comentarios; resumen al finalizar.
- Reels más fluidos: menos rebuilds por frame, cache de vídeo, miniaturas sin VideoFrame de red.
- Migración `051_live_stream_setup`.

## Alpha 3.0.5 (compilaciones de Android 66)

### Compilación 66
- Llamadas LiveKit: FCM `livekit_call` abre pantalla completa (Android notificación de llamadas + full-screen intent; iOS alerta + hint).
- Lives visibles: `active_live` en perfil (anillo EN VIVO / portada), rail «En vivo» en el feed, unirse como espectador.
- Sala live estilo TikTok: vídeo a pantalla completa, chat (DataChannel + API), likes y regalos (`context=live`).
- Migración `050_livekit_live_ux` (mensajes de live, likes/viewers, regalos en live).

## Alpha 3.0.4 (compilaciones de Android 63–65)

### Compilación 65
- Mis apps: ID y clave API visibles (ocultar con el ojito y copiar).
- Al tocar una app: HTML de «Iniciar sesión con TREVIX», pasos web/Android/iOS, ejemplo de token, política de uso, requisitos y responsabilidades.
- Regenerar clave API; las claves se guardan cifradas en el servidor para poder mostrarlas de nuevo.

### Compilación 64
- Corregido: Creador › Desarrollador ya se guarda en la base de datos (ENUM) y activa Mis apps.
- Mensaje informativo al elegir Desarrollador (como el de Artista musical).
- Desarrollador y admin ven cuántos usuarios han iniciado sesión en cada app OAuth.

### Compilación 63
- Corregido: tras personalizar Para ti al registrarse, ya no se queda cargando.
- «Creador de contenido» pasa a llamarse **Creador**; nueva categoría **Desarrollador**.
- Apps OAuth: crear app (icono, nombre, paquete o URL web, descripción), aprobación admin/mod, ID y clave API.
- Inicio de sesión con TREVIX para apps de terceros (solo foto, usuario, nombre y acceso; sin contraseñas).
- Login con **VINCRIPTAR** en app y web.

## Alpha 3.0.3 (compilaciones de Android 62)

### Compilación 62
- Bienvenida al suscribirse: tarjeta opaca, animación, sonido elegante y mensaje más claro.
- El suscriptor puede cancelar y recupera el 50 % en su monedero.
- El colaborador administra suscriptores: quitar acceso o hacer devolución completa.

## Alpha 3.0.2 (compilaciones de Android 61)

### Compilación 61
- Posts de suscriptores visibles en Para ti y perfil con banner «Suscríbete» (contenido desenfocado).
- Contenido +18 en feed, perfil y Reels con advertencia «Mirar» para mayores de edad.
- Animación de bienvenida al suscribirse a un colaborador.
- Billetera infinita para admin/moderador: compras de prueba sin acreditar ni notificar al otro usuario.

## Alpha 3.0.1 (compilaciones de Android 60)

### Compilación 60
- Colaborador: el pago de US$ 10 solo aplica si no se cumplen los requisitos; si se cumplen, la solicitud es gratis.
- Verificado al aceptar solo si la cuenta no tiene advertencias, restricciones ni otros problemas.
- Sigue el 80 % de ganancias para el colaborador.

## Alpha 3.0 (compilaciones de Android 59)

### Compilación 59
- Panel admin: diseño de usuarios y comunidades; restricción por horas/días también en web.
- Corrección del 500 del resumen de moderación (`AdminBadges`).
- Colaborador: solicitud abierta (pago único 10 USD), requisitos 500 seguidores + 100 vistas en una story (7 días), 80 % de ganancias, verificado al aceptar, impulso cada 90 días.

## Alpha 2.9 (compilaciones de Android 58)

### Compilación 58
- Textos de configuración: «comunidad» en lugar de «grupo».
- Botón Guardar en la barra superior: los cambios de configuración se aplican juntos, no uno a uno.

## Alpha 2.8 (compilaciones de Android 57)

### Compilación 57
- Pagos (Google Play, Nequi, PayPal) disponibles para todos los usuarios.
- Notificaciones al publicar en comunidades; audio se detiene al cambiar de sección o abrir un perfil.
- Enlaces PayPal bloqueados en perfiles.
- Restricciones parciales por horas/días (mensajes, posts, stories, comentarios, regalos, perfil, comunidades).
- Configuración avanzada de comunidades: reglas, quién publica, formatos, ocultar, bienvenida.

## Alpha 2.7 (compilaciones de Android 56)

### Compilación 56
- PayPal: el checkout se abre en el navegador in-app (no en la app nativa de PayPal), para poder pagar con otra cuenta distinta a la del comercio (`CANNOT_PAY_SELF`).

## Alpha 2.6 (compilaciones de Android 55)

### Compilación 55
- Compatibilidad Google Play 16 KB (NDK r28 + packaging).
- Tras registrarse: lista de personas para seguir (recomendada / cercana / FoF).
- Para ti más inteligente: seguidos, hashtags/temas, amigos de amigos y cercanía por ciudad.
- Publicar vuelve al Para ti al instante con barra de %; stories muestran el porcentaje en el avatar.

## Alpha 2.5 (compilaciones de Android 49–54)

### Compilación 54
- Ajustes: grupos expandibles (despliegan sus opciones al tocar), sin chips que recortaban el texto.

### Compilación 53
- Ajustes más limpios: lista estilo Instagram + TREVIX, grupos horizontales desplazables, buscador y aviso de confirmar correo.

### Compilación 52
- Ajustes rediseñados: hub con 11 categorías, búsqueda y accesos rápidos.
- Notificaciones correctas de like/comentario en foto de perfil y portada (texto, miniatura y apertura del visor).
- Medios PayPal/comprobante solo para moderadores y administradores; usuarios normales siguen con Google Play (y Nequi si aplica).

### Compilación 51
- Visor de foto estilo Facebook: nombre/pie abajo a la izquierda, like/comentario/compartir centrados; compartir con el sheet de posts; comentarios con hilos, reacciones, GIF/foto, reportar/eliminar/ocultar (migración `043`).

### Compilación 50
- Visor de foto de perfil: nombre legible en negro, imagen a pantalla, acciones como el feed (corazón rosa, comentario, repost) y composer de comentarios visible.

### Compilación 49
- Foto de perfil/portada: like y comentarios funcionan (rutas API, permisos y lectura de lista de comentarios).
- Se permite me gusta en la propia foto; avisos de comentario de foto ya no rompen la FK de `notifications`.

## Alpha 2.4 (compilación de Android 48)

### Compilación 48
- **LiveKit:** panel admin, API de sesiones y tokens JWT en el servidor; app con `livekit_client`, llamadas desde el chat y pantalla de sala.
- Migración `042_livekit` (`live_sessions`). Guía en `docs/LIVEKIT.md`.

## Alpha 2.3 (compilación de Android 47)

### Compilación 47
- PayPal: checkout en navegador dentro de la app; menos errores «Error interno del servidor» con recargas.
- Foto de perfil y portada: me gusta, comentarios, compartir, privacidad, pie de foto, texto alternativo y silenciar avisos de esa foto.

### Compilación 46
- Quitado el cambio de icono de la app (Ajustes › Apariencia).
- VINCRIPTAR: escáner con linterna, esquinas, destello al leer y código `XXXX-XXXX`.
- Comentarios con foto adjunta (API + app).
- Visor de foto de perfil/portada con opciones y deslizar galería del perfil.
- Historias: más fuentes y efectos de texto; pestaña Animación (pulso, rebote, etc.).
- PayPal Checkout: medio `paypal` en admin, credenciales en `config/local.php`, recarga en app.

## Alpha 2.2 (compilaciones de Android 37–45)

### Compilación 45
- **Equipo:** hub «Panel del equipo» con búsqueda, badges y todas las secciones del admin web.
- Nativo: usuarios, contenido, comunidades, auditoría, configuración; moderación (reportes, música, verificación) mejor enlazada.
- API: `badges` en `GET admin/dashboard`.

### Compilación 44
- VINCRIPTAR 2.0: QR estándar (`trevix://vincriptar/CODIGO`) + código legible `XXXX-XXXX`; escaneo con mobile_scanner (app) y jsQR (web).
- Sin anillo óptico VINCODE como método principal; TTL de enlace 90 s.
- iOS CI: copia PNG de iconos alternativos al `.app` antes de verificar.

### Compilación 43
- iOS iconos alternativos: `CFBundleIconFiles` + PNG @2x/@3x obligatorios en el `.app` (corrección de la rejilla vacía al cambiar icono).
- VINCRIPTAR: visual más limpio (anillo de enlace, sin «#»/partículas tipo QR); escaneo de cámara corregido (radio + color iOS/Android).
- App: si cierras una sesión desde Ajustes en otro dispositivo, este comprueba el token cada ~20 s y al volver al primer plano (antes podía quedar la UI abierta hasta la siguiente acción).

### Iconos, compartidos, privacidad y vinculación
- Iconos alternativos: adaptive Android sin referencia circular + `roundIcon`; PNG sueltos iOS para `setAlternateIconName`.
- Cambio de icono Android: no se desactiva el alias con el que abriste la sesión hasta cerrar la app (evita «aplicación desinstalada» y cierre forzado); diálogo para borrar accesos viejos en la pantalla de inicio.
- Cambio de icono Android (41+): activar el alias nuevo antes de desactivar los demás; sin reaplicar en cada arranque si ya coincide.
- iOS iconos alternativos: `CFBundleIconName` + appiconset completo en Assets (evita rejilla vacía al cambiar icono); PNG @2x/@3x en bundle + verificación post-build.
- Empaquetado iOS: CI falla si falta `CFBundleAlternateIcons` o PNG en Resources.
- El icono elegido en Apariencia se reaplica al arrancar solo si el lanzador no coincide.
- Contador de compartidos: suma repost + compartir externo + enviar por chat (UI local al instante).
- Privacidad de conexiones: quién ve seguidores y siguiendo (todos / seguidores / solo yo).
- **VINCRIPTAR** sustituye la vinculación por QR: el dispositivo nuevo genera un VINCODE (60 s); la cuenta iniciada escanea o introduce el código y autoriza (web, Android, iOS). UI alineada al design system (AuthBackground, Tx, anillo de escaneo).
- Sesiones con tipo de dispositivo, hora y cierre individual (app y web).


## Alpha 2.1 (compilación de Android 36)

### Chats y compartir
- Compartir a Instagram: publicación del feed (no Stories).
- Grupos: los administradores eligen quién puede enviar mensajes (todos o solo admins).
- Encuestas en los chats (crear y votar).
- Franja de activos: conectados primero y quienes se desconectaron hace menos de 24 h (`2h`, `12h`…).
- Chats cifrados: la bandeja muestra el contenido descifrado, no «Mensaje cifrado».
- Contador de mensajes enviados aún sin leer por la otra persona.
- Más fluidez en la lista de chats (animaciones y menos carga al sondear).

## Alpha 2.0 (compilación de Android 34–35)

### Corrección (compilación 35)
- Cambiar el icono en Android ya no deja la app como «desinstalada» (el lanzador usa activity-alias; MainActivity no se desactiva).
- Stickers/GIF de GIPHY: se sirven en formato GIF (no WebP animado) para que se vean en la app.

### Apariencia
- Icono de la app: original + onda, corazón, mensajes y marca (Ajustes › Apariencia y accesibilidad).
- Cinco temas de color: TREVIX (predeterminado), Océano, Atardecer, Bosque y Ember.

### Privacidad
- Bloqueo de app: Face ID (iOS), huella (Android), o PIN / patrón en ambos. Si está activo, pide verificación al abrir o volver a la app.

## Alpha 1.9 (compilación de Android 30; correcciones 31–33)

### App (compilación 33)
- «Para ti»: más variación al precargar/refrescar (misma lógica de intereses).
- Aviso al recibir me gusta en un comentario.
- Compartir post/reel con la imagen (WhatsApp, Facebook, Instagram y «Más opciones»).

### Dominio (compilación 32)
- La web y la API pasan a https://treviix.app; https://trevix.ond-s.com redirige al nuevo dominio.

### Corrección en Android (compilación 31)
- Descargar un reel, guardar una historia en video, el editor de reels y las fotos animadas cerraban la app al
  llegar al 100 % y no se guardaba nada. Ya se guardan con su marca de agua (en iPhone no pasaba).

### Chats privados
- Esconde los chats que quieras detrás de un PIN de 4 a 8 números: mantén pulsado un chat y toca «Privado» (en la
  web, «Mover a chats privados» en las opciones del chat).
- No salen en la bandeja, la búsqueda ni el contador de mensajes. Para verlos, escribe tu PIN en el buscador de los
  chats. Se vuelven a esconder al salir de la lista o si la app pasa más de un minuto en segundo plano.
- Sus avisos son discretos: solo «TREVIX · Tienes un mensaje nuevo», sin nombre, foto ni «Responder».
- Ajustes › Chats privados: crear o cambiar el PIN, exportar (un .txt con todos los mensajes, también los cifrados),
  vaciar y desactivar.
- ¿Olvidaste el PIN? Con la contraseña de tu cuenta puedes exportarlos; después se vacían y creas un PIN nuevo,
  como en los chats ocultos de WhatsApp.

## Alpha 1.8 (compilación de Android 29)

### Editor de video de reels
- Al terminar de grabar (o al elegir un video) se abre el editor: textos con fuentes, efectos y colores, emojis y
  stickers animados que se mueven, giran y agrandan con los dedos.
- Cada texto, emoji o sticker puede verse solo en una parte del video («Duración en el video»).
- Filtros y efectos: viñeta, cine, VHS, grano, destellos, corazones, luz cálida y marco.
- «Siguiente» graba todo en el video y abre la publicación para escribir la descripción.

### Fotos animadas
- En la galería de la cámara de reels, «Fotos»: elige hasta 8 y publícalas como reel en movimiento, en bucle o
  estáticas, de 2 a 8 segundos cada una. Quita fotos con la ✕ y añade más con «+».

### Publicar desde otras apps
- Android: comparte fotos, videos o enlaces con TREVIX desde cualquier app y elige historia, publicación o reel.
- iPhone: «Abrir en TREVIX» en fotos y videos (por ejemplo desde Archivos).

## Alpha 1.7 (compilación de Android 28)

### Países
- Todos los países del mundo (con Panamá) con su bandera, y un buscador para encontrarlos rápido en el perfil.

### Historias
- Collage: elige de 2 a 6 fotos, cambia el diseño, toca una foto para cambiarla, encuadrarla o quitarla, y ajusta
  bordes y esquinas.
- 11 fuentes y 9 efectos para los textos (fondo, suave, neón, contorno, sombra, 3D, glitch y degradado).
- La historia se sube en segundo plano con su progreso en tu círculo de la barra; si falla, queda en Borradores.
- Al descargar una historia se guarda como se publicó: con su canción, textos, stickers y filtro (también las fotos
  en movimiento).

### Reels
- Los grabados en 4:5 se ven en 4:5 desde la vista previa.
- Más luz con el flash: linterna al máximo y, con la cámara frontal, la pantalla al máximo brillo y un aro de luz
  más amplio.

### Música
- Las canciones se guardan en el teléfono y la siguiente se precarga: suenan al instante y sin cortes.

### Enviar por mensaje
- Comparte publicaciones y reels en tus chats (también en grupos y chats cifrados) desde «Compartir», con un
  mensaje opcional. En la web, desde el menú de la publicación.

### Avisos
- Tonos propios, suaves y elegantes para los mensajes y para la actividad.
- En Android los mensajes llegan antes: el aviso trae el mensaje y se muestra sin una consulta extra.

## Alpha 1.6 (compilación de Android 27)

### Feed y reels que aprenden lo que te gusta
- «Para ti» muestra primero lo que acabas de publicar (6 horas), después lo nuevo (48 horas) de tus intereses y
  luego el resto ordenado por afinidad, interacción y frescura.
- La IA (Gemini) clasifica cada publicación en temas (texto, hashtags y hasta 3 imágenes o la portada del video) y,
  una vez al día por persona, predice qué otros temas te van a gustar a partir de lo que te gustó. Feed y reels
  usan esos temas y predicciones además de los hashtags.

### «No me importa»
- En el menú de las publicaciones y de los reels de otras personas. Quita la publicación de tu feed (con
  «Deshacer») y resta peso a sus temas y hashtags para que veas menos contenido así.

### Contenido para adultos
- Quien publica puede marcarlo como +18 y la IA lo detecta si no se marcó. Solo lo ven los mayores de 18 años según
  su fecha de nacimiento (en el feed, los reels, los perfiles, la búsqueda y los enlaces). Lleva la etiqueta «+18».

### Encuestas
- Nueva publicación con pregunta y de 2 a 4 respuestas, de 1, 3 o 7 días. Un voto por persona; los resultados se
  ven después de votar o al terminar.

### Comentarios
- Me gusta y No me gusta en cada comentario (y en sus respuestas).

### Música
- Las fotos y textos con canción ya no muestran la tarjeta abajo: el nombre va bajo el autor y la canción suena sola
  mientras la publicación está a la vista, con un botón para silenciar la música de todas las publicaciones.
- Los reels del feed ya no muestran su música abajo: se escucha en Reels.
- Reels: los botones de sonido y cámara vuelven al borde derecho de la barra superior.

## Alpha 1.5 (compilación de Android 26)

### Sonidos de los reels
- Los reels con su propio audio publican un «Sonido original» en la biblioteca de música para que otras personas lo
  usen. No aparece en el perfil de quien lo creó (ni como artista ni como usuario): solo en el reel y en la biblioteca.
- Tocar el sonido de un reel abre su página: nombre, portada y los videos que lo usan (en rejilla; al tocar uno se
  reproducen en Reels en ese orden).
- Quien creó el reel puede cambiar el nombre del sonido y ponerle una portada (o quitarla) desde esa página.

### Listas de reproducción (creadores de contenido)
- Las cuentas de creador de contenido pueden crear listas de reproducción con sus reels. Se ven en la pestaña
  «Listas» del perfil, que reemplaza a «Hilos». Al reproducir desde la lista, los videos van en el orden en que se
  agregaron a la lista.
- Los reels se agregan desde el menú «⋯» del reel o de la publicación («Agregar a una lista»).
- Las cuentas de creador de contenido ya no publican hilos (la web, la app y el servidor lo impiden).

### «Para ti» según tus intereses
- El feed «Para ti» se ordena por los hashtags de lo que comentas, te gusta, guardas, compartes o ves durante un rato
  (8 s o más), además de la interacción, la frescura y las cuentas que sigues.

### Visualizaciones
- Cada publicación muestra a su autor cuántas personas la vieron (ícono de ojo). Nadie más ve ese número.

### Avisos push
- Mensajes, reacciones, comentarios, menciones, seguidores y avisos de TREVIX llegan al instante aunque la app esté
  cerrada, por Firebase Cloud Messaging (Android e iPhone), sin el aviso fijo de Android ni gasto extra de batería.
- Desde el panel se pueden enviar avisos a una persona o a todos los teléfonos.
- Si el teléfono no puede usar Firebase, la app sigue avisando como antes.

## Alpha 1.4 (compilación de Android 25)

### Descargar historias completas
- Historias › Descargar guarda lo que se publicó: el video o la foto con su canción (desde el punto elegido), los
  textos, stickers y el filtro. Una foto con canción se guarda como video con la duración de la historia; una foto
  sin canción, como imagen. El video sin canción conserva su propio audio.
- El plugin `trevix_video` acepta una imagen como entrada (`imageMs`) y encuadre sin recorte (`contain`, con franjas
  negras); el filtro se aplica antes del encuadre.

### Formato del texto al publicar
- Negrita, cursiva y viñetas en el compositor de la app y de la web. Se guardan como texto plano: `**negrita**`,
  `*cursiva*` y líneas con «• » (también «- » o «* » al inicio de línea). Lo muestran las publicaciones, comentarios,
  respuestas y biografías; el chat no. Los extractos (notificaciones, compartir) van sin marcas.

### Reels
- El sonido se muestra como en TikTok: nombre de la canción y artista (o «Sonido original · @usuario») que se desplaza
  si no cabe, y un disco giratorio con la portada. Tocarlos abre la pantalla del sonido.

### Correcciones
- Al cambiar el @usuario, el perfil propio ya no muestra «No encontramos a @anterior»: se recarga con el nuevo.
- Perfil: los botones Mensaje, Campana y Regalo ya no se montan sobre el nombre.
- Descargas: la app ya no se cierra ni queda en blanco al terminar una descarga. El aviso de progreso se cierra por
  sí mismo (no con «volver»), los menús no se cierran dos veces y, si la pila de pantallas queda vacía, la app vuelve
  al inicio en lugar de salir.

## Alpha 1.3 (compilación de Android 24)

### Cámara de reels
- Formato de grabación: pantalla completa (9:16) o 4:5. En 4:5 la vista previa oscurece lo que queda fuera del marco
  y el video final se recorta a 4:5.
- Efectos de cara como los de TikTok: gafas, gato, conejo, corona, corazones, rubor, pecas y bigote. Siguen la
  cara en la vista previa y quedan grabados en el video. Correcciones: filtro Rejuvenecer (ya existente), rubor y
  pecas. No hay deformación de la cara (afinar, ojos grandes).
- La detección de caras es del propio teléfono (Vision en iOS y el detector del sistema en Android), sin ML Kit ni
  Firebase. iOS sigue pidiendo 14.0.
- Plugin nativo nuevo `mobile/packages/trevix_video` (Media3 Transformer en Android, AVFoundation en iOS): recorta,
  aplica filtros, superpone imágenes animadas, añade un cierre y cambia el audio.

### Sonido original
- Un video público con su propio sonido (sin canción) registra un «Sonido original» a nombre de quien lo publica.
- Desde la pantalla del sonido: grabar un reel, usarlo en una historia, una nota o una publicación, o ponerlo en el
  perfil. También enlaza al video original.

### Borradores
- Perfil propio › Borradores: publicaciones, reels e historias guardados en el teléfono como borrador.

### Perfil y Guardado
- Las pestañas del perfil (Publicaciones, Exclusivas, Hilos, Multimedia, Música y Guardado) son iconos.
- Guardado tiene 3 categorías: Guardado (publicaciones y reels), Solo yo (publicaciones, reels e historias
  privadas; las historias «Solo yo» no se borran a las 24 horas) y Me gusta.

### Descargar reels
- Reels › Compartir › Descargar: el video se guarda con la marca de agua de TREVIX y @usuario (cambia de esquina a
  mitad del video), el filtro y la canción si se grabó con ella, y un cierre de 3 s con el logo, @usuario y la web.

## Alpha 1.2 (compilación de Android 23)

### Historias
- Nuevo creador: al abrirlo se ve la galería del teléfono dentro de la app (álbumes, duración de los videos, fotos
  en movimiento con la etiqueta LIVE), con una casilla para la cámara y el selector del sistema como alternativa.
  Si no hay permiso de Fotos, ofrece abrir los ajustes o elegir con el selector del sistema.
- Fotos en movimiento (Live Photos de iPhone y fotos en movimiento de Android, JPEG con el video incrustado): se
  pueden publicar como foto o como foto en movimiento (se reproduce en bucle, sin sonido, con la etiqueta LIVE en
  la app y en la web). Campo `live` de la API (migración `028_camara_reels_historias_live.sql`).
- Descargar una historia: solo quien la publica (app: menú y botón de la barra inferior; web: botón de descarga).
  En la app, los videos se guardan tal cual y las fotos con sus textos, stickers y filtro.
- Filtros nuevos en historias y reels: Rejuvenecer (suaviza la piel y da luz), Brillo, Rosa, Neón y Noir.

### Reels
- «Reel» (menú Crear y pantalla Reels) abre una cámara propia como la de TikTok:
  - Duración de 15 s, 30 s o 1 min, con barra de progreso por tramos; tocar el botón pausa y reanuda.
  - Música: con una canción elegida la cámara graba sin micrófono (ni la música ni el sonido de fuera entran en
    el video) y la canción suena a su compás al grabar, en la vista previa, en Reels y en la web (`song_sync`).
  - Cambiar de cámara, flash (linterna en la trasera; aro de luz en pantalla con la delantera), cuenta regresiva de
    3 a 10 s, filtros en vivo.
  - A la izquierda del botón de grabar está el botón para elegir un video de la galería.
  - Vista previa con cambio de filtro y «Siguiente» al compositor, que publica el filtro (`filter`) y la
    sincronización. El filtro se ve en Reels, el feed, el visor de fotos y la web.

### Otros
- Ajustes › Acerca de muestra la versión (Alpha 1.2).
- Permisos nuevos de Android: cámara y fotos/videos (Android 13+ con acceso parcial de Android 14).
