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
      fontFamilyFallback: [
        ...Tx.emojiFallback,
        'Android Emoji',
        'sans-serif',
      ],
    );

/// Secuencias de emoji: pictogramas, banderas, tonos de piel, selector de variante (FE0F), unión (200D) y etiquetas.
final emojiRun = RegExp(
  r'(?:[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2300}-\u{23FF}\u{2B00}-\u{2BFF}\u{2190}-\u{21FF}\u{203C}\u{2049}\u{25AA}\u{25AB}\u{25B6}\u{25C0}\u{25FB}-\u{25FE}\u{2934}\u{2935}\u{3030}\u{303D}\u{3297}\u{3299}\u{00A9}\u{00AE}\u{2122}\u{2139}\u{24C2}\u{E0020}-\u{E007F}][\u{FE0F}\u{200D}\u{1F3FB}-\u{1F3FF}\u{20E3}]*|[#*0-9]\u{FE0F}?\u{20E3})+',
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

/// Emojis dentro de un campo editable, dibujados con los mismos PNG del selector.
/// Conserva la longitud UTF-16 del texto para que el cursor y la selección no se desplacen.
List<InlineSpan> editableEmojiSpans(String text, {TextStyle? style}) {
  if (text.isEmpty || !TwemojiCatalog.loaded || !emojiRun.hasMatch(text)) {
    return [TextSpan(text: text, style: style)];
  }
  final size = style?.fontSize ?? 16;
  final spans = <InlineSpan>[];
  var plainStart = 0;

  void flush(int end) {
    if (end > plainStart) spans.add(TextSpan(text: text.substring(plainStart, end), style: style));
  }

  for (final m in emojiRun.allMatches(text)) {
    final run = m.group(0)!;
    var i = 0;
    while (i < run.length) {
      var end = (i + 32).clamp(0, run.length);
      String? found;
      for (; end > i; end--) {
        final slice = run.substring(i, end);
        if (TwemojiCatalog.pngAssetForEmoji(slice) != null) {
          found = slice;
          break;
        }
      }
      if (found == null) {
        final c = run.codeUnitAt(i);
        i += (c >= 0xD800 && c <= 0xDBFF && i + 1 < run.length) ? 2 : 1;
        continue;
      }
      final at = m.start + i;
      flush(at);
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: ExcludeSemantics(
          child: TwemojiEmoji(found, size: size * 1.15),
        ),
      ));
      if (found.length > 1) {
        spans.add(TextSpan(
          text: '\u2060' * (found.length - 1),
          style: const TextStyle(fontSize: 0.01, letterSpacing: 0),
        ));
      }
      i = end;
      plainStart = m.start + i;
    }
  }
  flush(text.length);
  return spans;
}

/// Campo de escritura que muestra los emojis TREVIX como imágenes.
class EmojiEditingController extends TextEditingController {
  EmojiEditingController({super.text}) {
    if (!TwemojiCatalog.loaded) {
      TwemojiCatalog.ready.addListener(_catalogReady);
      TwemojiCatalog.ensureLoaded();
    }
  }

  void _catalogReady() {
    TwemojiCatalog.ready.removeListener(_catalogReady);
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    if (!emojiRun.hasMatch(text)) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    if (!TwemojiCatalog.loaded) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    final base = style ?? const TextStyle();
    final composing = value.composing;
    if (withComposing && composing.isValid && !composing.isCollapsed && composing.end <= text.length) {
      // Un rango de composición puede cortar un emoji: en ese caso se dibuja el texto completo.
      final before = composing.textBefore(text);
      final inside = composing.textInside(text);
      final after = composing.textAfter(text);
      if (!emojiRun.hasMatch(inside)) {
        return TextSpan(style: base, children: [
          ...editableEmojiSpans(before, style: base),
          TextSpan(text: inside, style: base.merge(const TextStyle(decoration: TextDecoration.underline))),
          ...editableEmojiSpans(after, style: base),
        ]);
      }
    }
    return TextSpan(style: base, children: editableEmojiSpans(text, style: base));
  }

  @override
  void dispose() {
    TwemojiCatalog.ready.removeListener(_catalogReady);
    super.dispose();
  }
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
class EmojiNameField extends StatefulWidget {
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
  State<EmojiNameField> createState() => _EmojiNameFieldState();
}

class _EmojiNameFieldState extends State<EmojiNameField> {
  EmojiEditingController? _mirror;

  TextEditingController get _effective => _mirror ?? widget.controller;

  @override
  void initState() {
    super.initState();
    _attach();
  }

  void _attach() {
    if (widget.controller is EmojiEditingController) return;
    _mirror = EmojiEditingController(text: widget.controller.text);
    _mirror!.value = widget.controller.value;
    widget.controller.addListener(_fromOuter);
    _mirror!.addListener(_fromInner);
  }

  void _detach(TextEditingController outer) {
    final m = _mirror;
    if (m == null) return;
    outer.removeListener(_fromOuter);
    m.removeListener(_fromInner);
    m.dispose();
    _mirror = null;
  }

  void _fromOuter() {
    final m = _mirror;
    if (m != null && m.value != widget.controller.value) m.value = widget.controller.value;
  }

  void _fromInner() {
    final m = _mirror;
    if (m != null && widget.controller.value != m.value) widget.controller.value = m.value;
  }

  @override
  void didUpdateWidget(covariant EmojiNameField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _detach(oldWidget.controller);
      _attach();
    }
  }

  @override
  void dispose() {
    _detach(widget.controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _effective,
      maxLength: widget.maxLength,
      textCapitalization: widget.textCapitalization,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      inputFormatters: widget.inputFormatters,
      onSubmitted: widget.onSubmitted,
      autocorrect: widget.autocorrect,
      style: widget.style ?? Tx.body(16),
      cursorColor: Tx.purple500,
      decoration: widget.decoration,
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
    return ListenableBuilder(
      listenable: TwemojiCatalog.ready,
      builder: (context, _) => Text.rich(
        TextSpan(style: style, children: emojiSpans(text, style: style)),
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
      ),
    );
  }
}

/// Sustituto directo de [Text] que dibuja los emojis con las imágenes de TREVIX.
class TxEmojiText extends StatelessWidget {
  const TxEmojiText(
    this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
  });

  final String data;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    Widget plain() => Text(
          data,
          style: style,
          strutStyle: strutStyle,
          textAlign: textAlign,
          textDirection: textDirection,
          softWrap: softWrap,
          overflow: overflow,
          textScaler: textScaler,
          maxLines: maxLines,
          semanticsLabel: semanticsLabel,
        );
    if (data.isEmpty || !emojiRun.hasMatch(data)) return plain();
    return ListenableBuilder(
      listenable: TwemojiCatalog.ready,
      builder: (context, _) {
        if (!TwemojiCatalog.loaded) return plain();
        final effective = DefaultTextStyle.of(context).style.merge(style);
        return Text.rich(
          TextSpan(style: style, children: emojiSpans(data, style: effective)),
          strutStyle: strutStyle,
          textAlign: textAlign,
          textDirection: textDirection,
          softWrap: softWrap,
          overflow: overflow,
          textScaler: textScaler,
          maxLines: maxLines,
          semanticsLabel: semanticsLabel ?? data,
        );
      },
    );
  }
}
