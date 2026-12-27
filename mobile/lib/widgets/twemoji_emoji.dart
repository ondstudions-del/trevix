import 'package:flutter/material.dart';

import '../core/twemoji.dart';
import 'emoji_text.dart';

/// Glifo de emoji TREVIX empaquetado localmente (carga instantánea, sin red).
class TwemojiEmoji extends StatelessWidget {
  const TwemojiEmoji(this.emoji, {super.key, this.size = 28, this.opacity = 1});

  final String emoji;
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final asset = TwemojiCatalog.pngAssetForEmoji(emoji);
    final px = (size * 2).round().clamp(48, 144);
    final child = asset == null
        ? Text(emoji, style: emojiGlyphStyle(fontSize: size), textAlign: TextAlign.center)
        : Image.asset(
            asset,
            width: size,
            height: size,
            cacheWidth: px,
            cacheHeight: px,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            frameBuilder: (_, image, frame, synchronous) {
              if (synchronous || frame != null) return image;
              return SizedBox(
                width: size,
                height: size,
                child: FittedBox(
                  child: Text(
                    emoji,
                    style: emojiGlyphStyle(fontSize: size).copyWith(
                      fontFamilyFallback: const ['Apple Color Emoji', 'Noto Color Emoji', 'Segoe UI Emoji', 'Twemoji'],
                    ),
                  ),
                ),
              );
            },
            errorBuilder: (_, __, ___) => Text(emoji, style: emojiGlyphStyle(fontSize: size), textAlign: TextAlign.center),
          );
    if (opacity >= 1) return child;
    return Opacity(opacity: opacity, child: child);
  }
}
