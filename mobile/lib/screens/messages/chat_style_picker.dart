import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/chat_wallpaper.dart';
import '../../widgets/chat_wallpaper_scenes.dart';
import 'chat_style.dart';

/// Selector de tema o de fondo del chat. Devuelve la clave elegida.
Future<String?> pickChatStyle(
  BuildContext context, {
  required bool wallpaper,
  required bool group,
  required List<MapEntry<String, String>> options,
  required String theme,
  required String background,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .82),
      child: SheetFrame(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: _Picker(wallpaper: wallpaper, group: group, options: options, theme: theme, background: background),
      ),
    ),
  );
}

class _Picker extends StatelessWidget {
  const _Picker({required this.wallpaper, required this.group, required this.options, required this.theme, required this.background});

  final bool wallpaper;
  final bool group;
  final List<MapEntry<String, String>> options;
  final String theme;
  final String background;

  @override
  Widget build(BuildContext context) {
    final sections = <(String, List<MapEntry<String, String>>)>[];
    if (wallpaper) {
      final depth = options.where((o) => WallpaperScene.all[o.key]?.depth ?? false).toList();
      final fresh = options.where((o) => WallpaperScene.all.containsKey(o.key) && !WallpaperScene.all[o.key]!.depth).toList();
      final classic = options.where((o) => !WallpaperScene.all.containsKey(o.key)).toList();
      sections.addAll([(tr('Con profundidad 3D'), depth), (tr('Nuevos'), fresh), (tr('Clásicos'), classic)]);
    } else {
      final fresh = options.where((o) => ChatPalette.of(o.key).modern).toList();
      final classic = options.where((o) => !ChatPalette.of(o.key).modern).toList();
      sections.addAll([(tr('Nuevos'), fresh), (tr('Clásicos'), classic)]);
    }
    final current = wallpaper ? background : theme;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(wallpaper ? tr('Fondo del chat') : tr('Tema del chat'), style: Tx.display(19), textAlign: TextAlign.center),
      const SizedBox(height: 4),
      Text(group ? tr('Lo verán todos los miembros del grupo.') : tr('Lo verán los dos en este chat.'),
          style: Tx.body(13, color: Tx.onGlassMuted), textAlign: TextAlign.center),
      const SizedBox(height: 8),
      Flexible(
        child: LayoutBuilder(builder: (_, box) {
          final cols = box.maxWidth > 480 ? 4 : 3;
          final width = ((box.maxWidth - 12 * (cols - 1)) / cols).floorToDouble();
          return SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (title, list) in sections)
                if (list.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 14, 2, 10),
                    child: Text(title, style: Tx.display(15, weight: FontWeight.w700)),
                  ),
                  Wrap(spacing: 12, runSpacing: 14, children: [
                    for (final o in list)
                      GestureDetector(
                        onTap: () => Navigator.pop(context, o.key),
                        child: SizedBox(
                          width: width,
                          child: Column(children: [
                            ChatStylePreview(
                              palette: ChatPalette.of(wallpaper ? theme : o.key),
                              background: wallpaper ? o.key : background,
                              selected: o.key == current,
                              width: width,
                            ),
                            const SizedBox(height: 6),
                            Text(o.value, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: Tx.body(12.5, weight: o.key == current ? FontWeight.w700 : FontWeight.w500,
                                    color: o.key == current ? Tx.text : Tx.onGlassMuted)),
                          ]),
                        ),
                      ),
                  ]),
                ],
            ]),
          );
        }),
      ),
    ]);
  }
}

/// Miniatura de un chat con su fondo y dos burbujas.
class ChatStylePreview extends StatelessWidget {
  const ChatStylePreview({super.key, required this.palette, required this.background, required this.selected, required this.width});

  final ChatPalette palette;
  final String background;
  final bool selected;
  final double width;

  @override
  Widget build(BuildContext context) {
    final height = width * 1.32;
    final incoming = ChatPalette.incomingBubble(onWallpaper: false, palette: palette);
    final outgoing = ChatPalette.outgoingBubble(palette);
    Widget bubble(Color color, double w) => Container(
          width: w,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [BoxShadow(color: Colors.black.withAlpha(28), blurRadius: 3, offset: const Offset(0, 1))],
          ),
        );
    return Container(
      width: width,
      height: height,
      padding: EdgeInsets.all(selected ? 3 : 1),
      decoration: BoxDecoration(
        color: selected ? Tx.accent : Tx.border,
        borderRadius: BorderRadius.circular(Tx.radiusLg - 4),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(selected ? 13 : 15),
        child: Stack(fit: StackFit.expand, children: [
          ChatWallpaper.thumbnail(background),
          Positioned(left: 9, top: height * .22, child: bubble(incoming, width * .52)),
          Positioned(right: 9, top: height * .42, child: bubble(outgoing, width * .46)),
          Positioned(left: 9, top: height * .62, child: bubble(incoming, width * .34)),
          if (selected)
            Positioned(
              right: 6,
              top: 6,
              child: Container(
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Icon(CupertinoIcons.checkmark_circle_fill, size: 20, color: Tx.accent),
              ),
            ),
        ]),
      ),
    );
  }
}
