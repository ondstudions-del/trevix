import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/logo.dart';

/// Colores de cada estilo del chat (las claves las define el servidor en app.chat.themes).
class ChatPalette {
  const ChatPalette(this.start, this.end, {this.dark, this.light});

  final Color start;
  final Color end;

  /// Tonos propios de la burbuja enviada en los temas modernos.
  final Color? dark;
  final Color? light;

  bool get modern => dark != null;

  LinearGradient get gradient => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [start, end]);
  Color get accent => Color.lerp(start, end, .5)!;

  static const _legacy = <String, String>{
    'ocean': 'stadium',
    'forest': 'pride_sky',
  };

  static const _all = <String, ChatPalette>{
    'trevix': ChatPalette(Color(0xFF8B5CF6), Color(0xFF2563EB)),
    'sunset': ChatPalette(Color(0xFFFB923C), Color(0xFFDB2777)),
    'berry': ChatPalette(Color(0xFFF43F5E), Color(0xFF7E22CE)),
    'love': ChatPalette(Color(0xFFFF6FA5), Color(0xFFE11D48)),
    'gold': ChatPalette(Color(0xFFFBBF24), Color(0xFFD97706)),
    'lavender': ChatPalette(Color(0xFFC4B5FD), Color(0xFF8B5CF6)),
    'mono': ChatPalette(Color(0xFF71717A), Color(0xFF27272A)),
    'synthwave': ChatPalette(Color(0xFFF97316), Color(0xFF9333EA)),
    'stadium': ChatPalette(Color(0xFF38BDF8), Color(0xFF4F46E5)),
    'pride_sky': ChatPalette(Color(0xFF22D3EE), Color(0xFFE11D48)),
    'violet_hearts': ChatPalette(Color(0xFFF472B6), Color(0xFF7C3AED)),
    'rooftop': ChatPalette(Color(0xFFFBBF24), Color(0xFF7C3AED)),
    'iris': ChatPalette(Color(0xFFA78BFA), Color(0xFF5B4BDB), dark: Color(0xFF3F348F), light: Color(0xFFE6E1FF)),
    'lagoon': ChatPalette(Color(0xFF2DD4BF), Color(0xFF0E7490), dark: Color(0xFF11515C), light: Color(0xFFD3F5F1)),
    'ember_glow': ChatPalette(Color(0xFFFB923C), Color(0xFFC2410C), dark: Color(0xFF6E2F17), light: Color(0xFFFFE6D3)),
    'jade': ChatPalette(Color(0xFF6EE7B7), Color(0xFF047857), dark: Color(0xFF145240), light: Color(0xFFD6F6E7)),
    'cobalt': ChatPalette(Color(0xFF60A5FA), Color(0xFF1D4ED8), dark: Color(0xFF1C3A85), light: Color(0xFFDCE8FF)),
    'blush': ChatPalette(Color(0xFFFDA4C8), Color(0xFFBE4B82), dark: Color(0xFF682A4C), light: Color(0xFFFFE2EE)),
    'mocha': ChatPalette(Color(0xFFD6A77A), Color(0xFF7C4A2D), dark: Color(0xFF513628), light: Color(0xFFF3E4D6)),
    'slate': ChatPalette(Color(0xFF94A3B8), Color(0xFF334155), dark: Color(0xFF2E3847), light: Color(0xFFE2E8F0)),
    'orchid': ChatPalette(Color(0xFFE879F9), Color(0xFF9D2FB5), dark: Color(0xFF5E2670), light: Color(0xFFF8DEFF)),
    'citrus': ChatPalette(Color(0xFFFDE047), Color(0xFFA16207), dark: Color(0xFF5B4612), light: Color(0xFFFFF3C4)),
    'arctic': ChatPalette(Color(0xFF7DD3FC), Color(0xFF0369A1), dark: Color(0xFF154869), light: Color(0xFFD9F1FF)),
    'crimson': ChatPalette(Color(0xFFFB7185), Color(0xFF9F1239), dark: Color(0xFF6A1B2E), light: Color(0xFFFFDFE4)),
  };

  static ChatPalette of(String? key) {
    final k = key == null ? 'trevix' : (_legacy[key] ?? key);
    return _all[k] ?? _all['trevix']!;
  }

  static const _bubbleInk = Color(0xFF111B21);

  /// Burbujas enviadas: tinte del estilo del chat (iOS: pastel en claro, profundo en oscuro).
  static Color outgoingBubble(ChatPalette palette) {
    final own = Tx.isDark ? palette.dark : palette.light;
    if (own != null) return own;
    if (Tx.isDark) {
      return Color.lerp(palette.end, const Color(0xFF005C4B), 0.58)!;
    }
    final brand = Color.lerp(palette.start, palette.end, 0.45)!;
    return Color.lerp(const Color(0xFFFFFFFF), brand, 0.4)!;
  }

  static bool lightBubble(Color bg) => bg.computeLuminance() > 0.58;

  static Color outgoingForeground(ChatPalette palette) =>
      lightBubble(outgoingBubble(palette)) ? _bubbleInk : Colors.white;

  static Color incomingForeground() => Tx.isDark ? Colors.white : _bubbleInk;

  /// Recibidos: blanco opaco en claro; en oscuro gris azulado tipo iOS.
  static Color incomingBubble({required bool onWallpaper, ChatPalette? palette}) {
    if (palette != null && palette.modern) {
      return Tx.isDark
          ? Color.lerp(const Color(0xFF1C1C22), palette.end, .14)!
          : Color.lerp(const Color(0xFFFFFFFF), palette.start, .07)!;
    }
    return Tx.isDark ? const Color(0xFF1F2C33) : const Color(0xFFFFFFFF);
  }
}

/// Foto del chat: la de la persona o la del grupo (con un icono de grupo si no tiene foto).
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({super.key, required this.conversation, this.size = 56, this.online = false});

  final Conversation conversation;
  final double size;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    if (!c.isGroup) {
      final supportUser = context.read<AppState>().supportUsername;
      if (c.ixChat || isIxAccount(c.user.username, supportUsername: supportUser)) {
        return Stack(clipBehavior: Clip.none, children: [
          IxLogo(size: size, circular: true, glow: size >= 46),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: (size * .25).clamp(9.0, 15.0),
              height: (size * .25).clamp(9.0, 15.0),
              decoration: BoxDecoration(
                color: Tx.success,
                shape: BoxShape.circle,
                border: Border.all(color: Tx.bg, width: 2),
              ),
            ),
          ),
        ]);
      }
      return Avatar(user: c.user, size: size, online: online);
    }
    final url = c.group?.avatarUrl ?? c.user.avatarUrl;
    if (url != null) return ClipOval(child: NetImage(url, width: size, height: size));
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, gradient: ChatPalette.of(c.theme).gradient),
      child: Icon(CupertinoIcons.person_3_fill, color: Colors.white, size: size * .5),
    );
  }
}

/// Avatares que aparecen en el chat cuando falta de qué leer (marca de «Visto»).
class SeenAvatars extends StatelessWidget {
  const SeenAvatars({super.key, required this.users, this.size = 15});

  final List<User> users;
  final double size;

  @override
  Widget build(BuildContext context) {
    final shown = users.take(5).toList();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final u in shown) Padding(padding: const EdgeInsets.only(left: 2), child: Avatar(user: u, size: size)),
        if (users.length > shown.length)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text('+${users.length - shown.length}', style: Tx.body(10.5, color: Tx.subtle)),
          ),
      ],
    );
  }
}
