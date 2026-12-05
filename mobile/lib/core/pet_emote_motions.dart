import '../core/i18n.dart';

/// Movimientos de emote mapeados a clips reales del GLB Gobkit.
class PetEmoteMotion {
  const PetEmoteMotion({
    required this.id,
    required this.clip,
    required this.labelEs,
    required this.emoji,
  });

  final String id;
  final String clip;
  final String labelEs;
  final String emoji;

  String get label => tr(labelEs);
}

/// Clips disponibles según el pack del modelo.
class PetEmoteMotions {
  PetEmoteMotions._();

  static const animal = <PetEmoteMotion>[
    PetEmoteMotion(id: 'greet', clip: 'idle', labelEs: 'Saludo', emoji: '👋'),
    PetEmoteMotion(id: 'walk', clip: 'walk', labelEs: 'Paseo', emoji: '🚶'),
    PetEmoteMotion(id: 'action', clip: 'attack', labelEs: 'Acción', emoji: '⚡'),
    PetEmoteMotion(id: 'party', clip: 'attack', labelEs: 'Fiesta', emoji: '🎉'),
  ];

  static const christmas = <PetEmoteMotion>[
    PetEmoteMotion(id: 'greet', clip: 'Idle', labelEs: 'Saludo', emoji: '👋'),
    PetEmoteMotion(id: 'walk', clip: 'Walk', labelEs: 'Paseo', emoji: '🚶'),
    PetEmoteMotion(id: 'run', clip: 'Run', labelEs: 'Correr', emoji: '🏃'),
    PetEmoteMotion(id: 'action', clip: 'Attack', labelEs: 'Acción', emoji: '⚡'),
    PetEmoteMotion(id: 'dance', clip: 'Special', labelEs: 'Baile', emoji: '💃'),
    PetEmoteMotion(id: 'react', clip: 'Hit', labelEs: 'Reacción', emoji: '✨'),
  ];

  static List<PetEmoteMotion> forPack(String? pack) {
    if (pack == 'gobkit-human025') return christmas;
    return animal;
  }

  static PetEmoteMotion defaultForPack(String? pack) {
    final list = forPack(pack);
    return list.firstWhere((m) => m.id == 'dance' || m.id == 'party', orElse: () => list.first);
  }

  static PetEmoteMotion? byId(String? pack, String? id) {
    if (id == null || id.isEmpty) return null;
    for (final m in forPack(pack)) {
      if (m.id == id) return m;
    }
    return null;
  }

  static String clipFor({required String? pack, String? motionId, String? clipHint}) {
    if (clipHint != null && clipHint.isNotEmpty) return clipHint;
    final m = byId(pack, motionId) ?? defaultForPack(pack);
    return m.clip;
  }

  /// Extrae el clip desde `gif.kind` (`emote:Walk`) o query `?a=` de la URL.
  static String? parseClipFromGif({String? kind, String? url}) {
    final k = kind ?? '';
    if (k.startsWith('emote:') && k.length > 6) return k.substring(6);
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    final a = uri?.queryParameters['a'];
    return (a != null && a.isNotEmpty) ? a : null;
  }

  static String? parseMotionIdFromGif({String? kind, String? url}) {
    final k = kind ?? '';
    if (k.startsWith('emote_m:') && k.length > 8) return k.substring(8);
    final uri = Uri.tryParse(url ?? '');
    final m = uri?.queryParameters['m'];
    return (m != null && m.isNotEmpty) ? m : null;
  }
}
