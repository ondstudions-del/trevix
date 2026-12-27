import 'package:flutter/material.dart';

import '../core/twemoji.dart';
import 'emoji_text.dart';
import 'rich_body.dart';

/// Texto del compositor con negrita/cursiva en vivo (sin asteriscos visibles).
/// Al publicar se convierte a «**…**» / «*…*» / «- » para RichBody y la web.
class StyledBodyController extends TextEditingController {
  StyledBodyController({String markdown = ''}) {
    final (plain, marks) = parseMarks(markdown);
    value = TextEditingValue(
      text: plain,
      selection: TextSelection.collapsed(offset: plain.length),
    );
    _marks = List.of(marks);
    _prev = plain;
    addListener(_onEdit);
    if (!TwemojiCatalog.loaded) {
      TwemojiCatalog.ready.addListener(_catalogReady);
      TwemojiCatalog.ensureLoaded();
    }
  }

  void _catalogReady() {
    TwemojiCatalog.ready.removeListener(_catalogReady);
    notifyListeners();
  }

  List<TextMark> _marks = [];
  String _prev = '';
  bool typingBold = false;
  bool typingItalic = false;
  TextSelection _sel = const TextSelection.collapsed(offset: 0);

  List<TextMark> get marks => List.unmodifiable(_marks);

  @override
  set value(TextEditingValue newValue) {
    final kept = newValue.selection.isValid ? newValue.selection : null;
    if (kept != null) _sel = kept;
    super.value = newValue;
  }

  TextSelection get savedSelection {
    if (selection.isValid) return selection;
    return _sel;
  }

  void _onEdit() {
    final next = text;
    final prev = _prev;
    if (next == prev) {
      if (selection.isValid) _sel = selection;
      return;
    }
    _marks = _shiftMarks(prev, next, _marks);
    if (typingBold || typingItalic) {
      final (pre, _) = _diff(prev, next);
      final inserted = next.length - prev.length;
      if (inserted > 0 && pre >= 0) {
        final from = pre;
        final to = pre + inserted;
        if (typingBold) _marks = _mergeMark(_marks, TextMark(from, to, bold: true));
        if (typingItalic) _marks = _mergeMark(_marks, TextMark(from, to, bold: false));
      }
    }
    _prev = next;
    if (selection.isValid) _sel = selection;
    _continueBullet(prev, next);
  }

  /// Tras Enter en una línea con viñeta, abre otra; si la viñeta está vacía, la quita.
  void _continueBullet(String prev, String next) {
    final sel = selection;
    if (!sel.isCollapsed || !sel.isValid || sel.baseOffset < 1) return;
    if (next.length != prev.length + 1 || next[sel.baseOffset - 1] != '\n') return;
    if (next.substring(0, sel.baseOffset - 1) + next.substring(sel.baseOffset) != prev) return;
    final caret = sel.baseOffset;
    final from = next.lastIndexOf('\n', caret - 2) + 1;
    final line = next.substring(from, caret - 1);
    const bullet = '• ';
    if (!line.startsWith(bullet) && !line.startsWith('- ')) return;
    final prefix = line.startsWith(bullet) ? bullet : '- ';
    removeListener(_onEdit);
    if (line == prefix || line == bullet.trimRight()) {
      final t = next.replaceRange(from, caret, '');
      _prev = t;
      value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: from));
    } else {
      final t = next.replaceRange(caret, caret, prefix);
      _prev = t;
      value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: caret + prefix.length));
    }
    addListener(_onEdit);
  }

  /// Cuerpo listo para la API (markdown que entiende RichBody / la web).
  String toMarkdown() => encodeMarks(text, _marks);

  /// Sustituye el contenido por un texto con marcas (p. ej. al retomar un borrador).
  void loadMarkdown(String markdown) {
    removeListener(_onEdit);
    final (plain, marks) = parseMarks(markdown);
    _marks = List.of(marks);
    _prev = plain;
    typingBold = false;
    typingItalic = false;
    value = TextEditingValue(text: plain, selection: TextSelection.collapsed(offset: plain.length));
    addListener(_onEdit);
    notifyListeners();
  }

  void toggleBold() {
    _toggle(bold: true);
  }

  void toggleItalic() {
    _toggle(bold: false);
  }

  void toggleBullets() {
    final sel = savedSelection;
    final text = this.text;
    var start = sel.start.clamp(0, text.length);
    var end = sel.end.clamp(0, text.length);
    if (start > end) {
      final t = start;
      start = end;
      end = t;
    }
    const bullet = '• ';
    final from = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    final lineEnd = text.indexOf('\n', end);
    final to = lineEnd == -1 ? text.length : lineEnd;
    final lines = text.substring(from, to).split('\n');
    bool isBullet(String l) => l.startsWith(bullet) || l.startsWith('- ');
    String strip(String l) {
      if (l.startsWith(bullet)) return l.substring(bullet.length);
      if (l.startsWith('- ')) return l.substring(2);
      return l;
    }

    final all = lines.every(isBullet);
    final next = lines.map((l) => all ? strip(l) : (isBullet(l) ? l : '$bullet$l')).join('\n');
    final delta = next.length - (to - from);
    _applyText(text.replaceRange(from, to, next), from + next.length);
    if (delta != 0) {
      _marks = [
        for (final m in _marks)
          if (m.end <= from)
            m
          else if (m.start >= to)
            TextMark(m.start + delta, m.end + delta, bold: m.bold)
          else
            TextMark(m.start < from ? m.start : from, m.end > to ? m.end + delta : from + next.length, bold: m.bold),
      ];
    }
  }

  void _toggle({required bool bold}) {
    final sel = savedSelection;
    var start = sel.start.clamp(0, text.length);
    var end = sel.end.clamp(0, text.length);
    if (start > end) {
      final t = start;
      start = end;
      end = t;
    }
    if (start == end) {
      if (bold) {
        typingBold = !typingBold;
      } else {
        typingItalic = !typingItalic;
      }
      notifyListeners();
      return;
    }
    final covered = _marks.where((m) => m.bold == bold && m.start <= start && m.end >= end).toList();
    if (covered.isNotEmpty) {
      _marks = [
        for (final m in _marks)
          if (m.bold != bold || m.end <= start || m.start >= end)
            m
          else ..._splitRemove(m, start, end),
      ];
      if (bold) typingBold = false;
      if (!bold) typingItalic = false;
    } else {
      _marks = _mergeMark(_marks, TextMark(start, end, bold: bold));
      if (bold) typingBold = true;
      if (!bold) typingItalic = true;
    }
    _prev = text;
    notifyListeners();
  }

  void _applyText(String next, int caret) {
    _prev = next;
    value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: caret));
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final base = style ?? const TextStyle();
    final t = text;
    if (t.isEmpty || _marks.isEmpty) {
      if (t.isNotEmpty && emojiRun.hasMatch(t)) {
        return TextSpan(style: base, children: editableEmojiSpans(t, style: base));
      }
      return TextSpan(style: base, text: t);
    }
    final points = <int>{0, t.length};
    for (final m in _marks) {
      points.add(m.start.clamp(0, t.length));
      points.add(m.end.clamp(0, t.length));
    }
    final sorted = points.toList()..sort();
    final children = <InlineSpan>[];
    for (var i = 0; i < sorted.length - 1; i++) {
      final a = sorted[i];
      final b = sorted[i + 1];
      if (a >= b) continue;
      final bold = _marks.any((m) => m.bold && m.start <= a && m.end >= b);
      final italic = _marks.any((m) => !m.bold && m.start <= a && m.end >= b);
      final segmentStyle = base.copyWith(
        fontWeight: bold ? FontWeight.w800 : null,
        fontStyle: italic ? FontStyle.italic : null,
      );
      children.addAll(editableEmojiSpans(t.substring(a, b), style: segmentStyle));
    }
    return TextSpan(style: base, children: children);
  }

  @override
  void dispose() {
    TwemojiCatalog.ready.removeListener(_catalogReady);
    removeListener(_onEdit);
    super.dispose();
  }
}

(int, int) _diff(String prev, String next) {
  var i = 0;
  while (i < prev.length && i < next.length && prev[i] == next[i]) {
    i++;
  }
  var pe = prev.length;
  var ne = next.length;
  while (pe > i && ne > i && prev[pe - 1] == next[ne - 1]) {
    pe--;
    ne--;
  }
  return (i, pe);
}

List<TextMark> _shiftMarks(String prev, String next, List<TextMark> marks) {
  if (marks.isEmpty) return marks;
  final (i, pe) = _diff(prev, next);
  final deleted = pe - i;
  final inserted = next.length - (prev.length - deleted);
  final ne = i + inserted;
  return [
    for (final m in marks)
      if (m.end <= i)
        m
      else if (m.start >= pe)
        TextMark(m.start - deleted + inserted, m.end - deleted + inserted, bold: m.bold)
      else if (m.start >= i && m.end <= pe)
        ...const <TextMark>[]
      else
        TextMark(
          m.start < i ? m.start : i,
          m.end > pe ? m.end - deleted + inserted : ne,
          bold: m.bold,
        ),
  ];
}

List<TextMark> _splitRemove(TextMark m, int start, int end) {
  final out = <TextMark>[];
  if (m.start < start) out.add(TextMark(m.start, start, bold: m.bold));
  if (m.end > end) out.add(TextMark(end, m.end, bold: m.bold));
  return out;
}

List<TextMark> _mergeMark(List<TextMark> marks, TextMark add) {
  final other = marks.where((m) => m.bold != add.bold).toList();
  var start = add.start;
  var end = add.end;
  final rest = <TextMark>[];
  for (final m in marks.where((m) => m.bold == add.bold)) {
    if (m.end < start || m.start > end) {
      rest.add(m);
    } else {
      if (m.start < start) start = m.start;
      if (m.end > end) end = m.end;
    }
  }
  return [...other, ...rest, TextMark(start, end, bold: add.bold)];
}

/// Vuelve a markdown: «**negrita**», «*cursiva*» y viñetas «- ».
String encodeMarks(String plain, List<TextMark> marks) {
  var text = plain.replaceAll(RegExp(r'^• ', multiLine: true), '- ');
  if (marks.isEmpty) return text;

  bool boldAt(int i) => marks.any((m) => m.bold && m.start <= i && i < m.end);
  bool italicAt(int i) => marks.any((m) => !m.bold && m.start <= i && i < m.end);

  // Los rangos están sobre el texto con «• »; al cambiar a «- » la longitud no cambia (ambos 2 chars).
  final out = StringBuffer();
  var bold = false;
  var italic = false;
  for (var i = 0; i <= text.length; i++) {
    final nb = i < text.length && boldAt(i);
    final ni = i < text.length && italicAt(i);
    if (italic && !ni) {
      out.write('*');
      italic = false;
    }
    if (bold && !nb) {
      out.write('**');
      bold = false;
    }
    if (!bold && nb) {
      out.write('**');
      bold = true;
    }
    if (!italic && ni) {
      out.write('*');
      italic = true;
    }
    if (i < text.length) out.write(text[i]);
  }
  return out.toString();
}
