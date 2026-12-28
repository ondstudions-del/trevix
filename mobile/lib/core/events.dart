import 'package:flutter/foundation.dart';

import '../models/models.dart';

/// Publicación recién creada desde cualquier pantalla (el inicio y el perfil la insertan arriba).
final postCreated = ValueNotifier<Post?>(null);

/// Cambió la publicación anclada del perfil propio: (id del autor, id de la publicación, si quedó anclada).
final postPinChanged = ValueNotifier<(int, int, bool)?>(null);

/// Se publicó o eliminó una historia propia (la barra de historias se recarga).
final storiesChanged = ValueNotifier<int>(0);

/// Historia que se sube en segundo plano: avance de 0 a 1 (null si no hay ninguna). Se ve en «Tu historia».
final storyUploadProgress = ValueNotifier<double?>(null);

/// Publicación que se sube en segundo plano (el inicio muestra la barra de % y sigue usable).
final postUploadProgress = ValueNotifier<double?>(null);

/// Se publicó o eliminó la nota propia (la barra de historias y el perfil se recargan).
final notesChanged = ValueNotifier<int>(0);

/// Pestaña del inicio que debe mostrarse (un aviso del teléfono abre la de notificaciones). -1 = ninguna.
final homeTabRequest = ValueNotifier<int>(-1);

/// Los contadores de avisos/mensajes cambiaron: las pantallas de notificaciones pueden refrescar la lista.
final activityPulse = ValueNotifier<int>(0);

/// Pulso de chat: id de conversación a refrescar ya (0 = bandeja / cualquiera). Sube con FCM o al volver online.
final chatPulse = ValueNotifier<int>(0);

/// Profundidad de pantallas de mensajería abiertas (bandeja / chat). LiveAlert no molesta si > 0.
final messagesSurfaceDepth = ValueNotifier<int>(0);
