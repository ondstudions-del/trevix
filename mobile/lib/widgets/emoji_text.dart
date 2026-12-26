import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/twemoji.dart';
import 'twemoji_emoji.dart';

/// Estilo para dibujar emojis con la fuente del sistema (fallback si no hay glifo propio).
TextStyle emojiGlyphStyle({double fontSize = 28, Color? color, double height = 1.15}) => TextStyle(
      inherit: false,
      fontSize: fontSize,
      height: height,
      color: color ?? const Color(0xFF000000),
      fontFamilyFallback: const [
        'Twemoji',
        'Apple Color Emoji',
        'Segoe UI Emoji',
        'Noto Color Emoji',
        'NotoColorEmoji',
        'Android Emoji',
        'sans-serif',
      ],
    );

/// Secuencias de emoji: pictogramas, banderas, tonos de piel, selector de variante (FE0F), unión (200D) y etiquetas.
final emojiRun = RegExp(
  r'(?:[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2300}-\u{23FF}\u{2B00}-\u{2BFF}\u{2190}-\u{21FF}\u{3030}\u{303D}\u{3297}\u{3299}\u{00A9}\u{00AE}\u{2122}\u{2139}\u{24C2}\u{E0020}-\u{E007F}][\u{FE0F}\u{200D}\u{1F3FB}-\u{1F3FF}\u{20E3}]*|[#*0-9]\u{FE0F}?\u{20E3})+',
  unicode: true,
);

/// El texto es solo emojis (hasta [max] secuencias), para mostrarlo en grande como en Messenger.
bool isOnlyEmoji(String text, {int max = 3}) {
  final t = text.trim();
  if (t.isEmpty || t.length > 40) return false;
  if (t.replaceAll(emojiRun, '').trim().isNotEmpty) return false;
  final runs = t.characters.where((c) => c.trim().isNotEmpty).length;
  return runs <= max;
}

/// Parte [text] en tramos de texto y de emoji TREVIX (WidgetSpan) cuando el catálogo está listo.
List<InlineSpan> emojiSpans(String text, {TextStyle? style}) {
  final size = style?.fontSize ?? 16;
  final spans = <InlineSpan>[];
  var last = 0;
  for (final m in emojiRun.allMatches(text)) {
    if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start), style: style));
    final run = m.group(0)!;
    if (TwemojiCatalog.loaded) {
      var i = 0;
      while (i < run.length) {
        var matched = false;
        final max = (i + 32).clamp(0, run.length);
        for (var end = max; end > i; end--) {
          final slice = run.substring(i, end);
          if (TwemojiCatalog.isAllowed(slice)) {
            spans.add(WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: size * .04),
                child: TwemojiEmoji(slice, size: size * 1.15),
              ),
            ));
            i = end;
            matched = true;
            break;
          }
        }
        if (!matched) {
          final c = run.codeUnitAt(i);
          final take = (c >= 0xD800 && c <= 0xDBFF && i + 1 < run.length) ? 2 : 1;
          final slice = run.substring(i, i + take);
          spans.add(TextSpan(
            text: slice,
            style: emojiGlyphStyle(fontSize: size, color: style?.color, height: style?.height ?? 1.15).copyWith(shadows: const []),
          ));
          i += take;
        }
      }
    } else {
      spans.add(TextSpan(
        text: run,
        style: emojiGlyphStyle(fontSize: size, color: style?.color, height: style?.height ?? 1.15).copyWith(shadows: const []),
      ));
    }
    last = m.end;
  }
  if (last < text.length) spans.add(TextSpan(text: text.substring(last), style: style));
  return spans;
}

/// Texto de una línea o varias cuyos emojis se dibujan con los PNG de TREVIX.
class EmojiText extends StatelessWidget {
  const EmojiText(
    this.text, {
    super.key,
    required this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;
  final TextStyle style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TwemojiCatalog.ready,
      builder: (context, _) => Text.rich(
        TextSpan(style: style, children: emojiSpans(text, style: style)),
        maxLines: maxLines,
        overflow: overflow ?? TextOverflow.clip,
        textAlign: textAlign,
      ),
    );
  }
}

/// Campo de nombre: el texto se escribe normal y los emojis se pintan con los PNG de TREVIX.
class EmojiNameField extends StatelessWidget {
  const EmojiNameField({
    super.key,
    required this.controller,
    required this.decoration,
    this.style,
    this.maxLength,
    this.textCapitalization = TextCapitalization.none,
    this.overlayPadding,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.onSubmitted,
    this.autocorrect = true,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final TextStyle? style;
  final int? maxLength;
  final TextCapitalization textCapitalization;
  final EdgeInsetsGeometry? overlayPadding;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onSubmitted;
  final bool autocorrect;

  @override
  Widget build(BuildContext context) {
    final textStyle = style ?? Tx.body(16);
    return ListenableBuilder(
      listenable: Listenable.merge([controller, TwemojiCatalog.ready]),
      builder: (context, _) {
        final hasEmoji = emojiRun.hasMatch(controller.text);
        final pad = overlayPadding ??
            decoration.contentPadding ??
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15);
        return Stack(
          children: [
            TextField(
              controller: controller,
              maxLength: maxLength,
              textCapitalization: textCapitalization,
              keyboardType: keyboardType,
              textInputAction: textInputAction,
              autofillHints: autofillHints,
              inputFormatters: inputFormatters,
              onSubmitted: onSubmitted,
              autocorrect: autocorrect,
              style: hasEmoji ? textStyle.copyWith(color: Colors.transparent) : textStyle,
              cursorColor: Tx.purple500,
              decoration: decoration,
            ),
            if (hasEmoji)
              Positioned.fill(
                child: IgnorePointer(
                  child: Padding(
                    padding: pad,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: EmojiText(
                        controller.text,
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: textStyle,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Texto con sombra (sobre video o fotos) cuyos emojis se ven limpios.
class ShadowText extends StatelessWidget {
  const ShadowText(this.text, {super.key, required this.style, this.maxLines, this.overflow, this.textAlign});

  final String text;
  final TextStyle style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(style: style, children: emojiSpans(text)),
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}
