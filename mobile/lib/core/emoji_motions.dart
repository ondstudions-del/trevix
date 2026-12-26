import 'i18n.dart';

/// Gestos animados del teclado de emojis TREVIX (estilo emotes).
enum EmojiMotionKind {
  bounce,
  wave,
  spin,
  jump,
  wiggle,
  pulse,
  nod,
  party,
}

class EmojiMotion {
  const EmojiMotion({
    required this.id,
    required this.kind,
    required this.labelEs,
    required this.emoji,
  });

  final String id;
  final EmojiMotionKind kind;
  final String labelEs;
  final String emoji;

  String get label => tr(labelEs);
}

/// Catálogo de gestos disponibles al mantener pulsado un emoji.
class EmojiMotions {
  EmojiMotions._();

  static const all = <EmojiMotion>[
    EmojiMotion(id: 'bounce', kind: EmojiMotionKind.bounce, labelEs: 'Saludo', emoji: '👋'),
    EmojiMotion(id: 'wave', kind: EmojiMotionKind.wave, labelEs: 'Onda', emoji: '🌊'),
    EmojiMotion(id: 'jump', kind: EmojiMotionKind.jump, labelEs: 'Salto', emoji: '⬆️'),
    EmojiMotion(id: 'wiggle', kind: EmojiMotionKind.wiggle, labelEs: 'Bailoteo', emoji: '💃'),
    EmojiMotion(id: 'spin', kind: EmojiMotionKind.spin, labelEs: 'Giro', emoji: '🔄'),
    EmojiMotion(id: 'pulse', kind: EmojiMotionKind.pulse, labelEs: 'Latido', emoji: '💓'),
    EmojiMotion(id: 'nod', kind: EmojiMotionKind.nod, labelEs: 'Asentir', emoji: '🙂'),
    EmojiMotion(id: 'party', kind: EmojiMotionKind.party, labelEs: 'Fiesta', emoji: '🎉'),
  ];

  static EmojiMotion get defaultMotion => all.first;

  static EmojiMotion byId(String? id) {
    if (id == null || id.isEmpty) return defaultMotion;
    return all.firstWhere((m) => m.id == id, orElse: () => defaultMotion);
  }

  /// Gesto sugerido según el emoji (caras, corazones, manos…).
  static EmojiMotion suggestFor(String emoji) {
    if (emoji.contains('❤') || emoji.contains('💕') || emoji.contains('💖') || emoji.contains('💗')) {
      return byId('pulse');
    }
    if (emoji.contains('🎉') || emoji.contains('🎊') || emoji.contains('🥳')) {
      return byId('party');
    }
    if (emoji.contains('👋') || emoji.contains('🤚') || emoji.contains('✋')) {
      return byId('wave');
    }
    if (emoji.contains('😂') || emoji.contains('🤣') || emoji.contains('😆')) {
      return byId('wiggle');
    }
    if (emoji.contains('👍') || emoji.contains('👌') || emoji.contains('✌️')) {
      return byId('bounce');
    }
    if (emoji.contains('🔥') || emoji.contains('⚡') || emoji.contains('💥')) {
      return byId('jump');
    }
    return defaultMotion;
  }
}
