import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import 'rich_body.dart';

/// Negrita, cursiva y viñetas para el texto de [controller]: escribe «**texto**», «*texto*» y «- »
/// (RichBody y la web lo muestran formateado). Al tocar un botón se aplica al instante sobre la
/// selección guardada (el TextField no pierde el tramo al enfocarse la barra). En una línea con
/// viñeta, Enter abre otra; en una viñeta vacía, la quita.
class FormatBar extends StatefulWidget {
  const FormatBar({super.key, required this.controller, this.focusNode, this.color, this.showPreview = true});

  final TextEditingController controller;
  final FocusNode? focusNode;
  final Color? color;

  /// Vista previa con negrita/cursiva/viñetas debajo del campo mientras escribes.
  final bool showPreview;

  @override
  State<FormatBar> createState() => _FormatBarState();
}

class _FormatBarState extends State<FormatBar> {
  static const _bullet = '- ';
  late String _last = widget.controller.text;
  TextSelection _sel = const TextSelection.collapsed(offset: 0);

  @override
  void initState() {
    super.initState();
    _sel = _validSel(widget.controller.selection) ?? TextSelection.collapsed(offset: widget.controller.text.length);
    widget.controller.addListener(_onChange);
  }

  @override
  void didUpdateWidget(covariant FormatBar old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onChange);
      widget.controller.addListener(_onChange);
      _last = widget.controller.text;
      _sel = _validSel(widget.controller.selection) ?? TextSelection.collapsed(offset: widget.controller.text.length);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChange);
    super.dispose();
  }

  TextSelection? _validSel(TextSelection s) => s.isValid ? s : null;

  void _onChange() {
    final c = widget.controller;
    final text = c.text;
    final before = _last;
    _last = text;
    final kept = _validSel(c.selection);
    if (kept != null) _sel = kept;
    if (widget.showPreview && mounted) setState(() {});
    final caret = c.selection.baseOffset;
    if (!c.selection.isCollapsed || caret < 1 || text.length != before.length + 1 || text[caret - 1] != '\n') return;
    if (text.substring(0, caret - 1) + text.substring(caret) != before) return;
    final from = text.lastIndexOf('\n', caret - 2) + 1;
    final line = text.substring(from, caret - 1);
    if (!line.startsWith(_bullet) && !line.startsWith('• ')) return;
    final prefix = line.startsWith(_bullet) ? _bullet : '• ';
    if (line == prefix) {
      _set(text.replaceRange(from, caret, ''), from);
    } else {
      _set(text.replaceRange(caret, caret, prefix), caret + prefix.length);
    }
  }

  void _set(String text, int start, [int? end]) {
    _last = text;
    final sel = TextSelection(baseOffset: start, extentOffset: end ?? start);
    _sel = sel;
    widget.controller.value = TextEditingValue(text: text, selection: sel);
    widget.focusNode?.requestFocus();
    if (widget.showPreview && mounted) setState(() {});
  }

  (int, int) _range() {
    final text = widget.controller.text;
    final sel = _validSel(widget.controller.selection) ?? _sel;
    var start = sel.start.clamp(0, text.length);
    var end = sel.end.clamp(0, text.length);
    if (start > end) {
      final t = start;
      start = end;
      end = t;
    }
    return (start, end);
  }

  void _wrap(String mark) {
    HapticFeedback.selectionClick();
    final text = widget.controller.text;
    final (start, end) = _range();
    final n = mark.length;
    final wrapped = start >= n &&
        end + n <= text.length &&
        text.substring(start - n, start) == mark &&
        text.substring(end, end + n) == mark &&
        (n == 2 || start < 2 || text.substring(start - 2, start) != '**');
    if (wrapped) {
      _set(text.replaceRange(end, end + n, '').replaceRange(start - n, start, ''), start - n, end - n);
    } else if (start == end) {
      _set(text.replaceRange(start, start, '$mark$mark'), start + n, start + n);
    } else {
      _set(text.replaceRange(start, end, '$mark${text.substring(start, end)}$mark'), start + n, end + n);
    }
  }

  void _bullets() {
    HapticFeedback.selectionClick();
    final text = widget.controller.text;
    final (start, end) = _range();
    final from = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    final lineEnd = text.indexOf('\n', end);
    final to = lineEnd == -1 ? text.length : lineEnd;
    final lines = text.substring(from, to).split('\n');
    bool isBullet(String l) => l.startsWith(_bullet) || l.startsWith('• ');
    String strip(String l) {
      if (l.startsWith(_bullet)) return l.substring(_bullet.length);
      if (l.startsWith('• ')) return l.substring(2);
      return l;
    }

    final all = lines.every(isBullet);
    final next = lines.map((l) => all ? strip(l) : (isBullet(l) ? l : '$_bullet$l')).join('\n');
    _set(text.replaceRange(from, to, next), from + next.length);
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Tx.muted;
    final text = widget.controller.text;
    final hasMarks = text.contains('**') || RegExp(r'(?<!\*)\*(?!\*)').hasMatch(text) || text.contains('- ') || text.contains('• ');
    Widget button(String label, Widget child, VoidCallback onTap) => Tooltip(
          message: label,
          child: Semantics(
            button: true,
            label: label,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(width: 40, height: 36, child: Center(child: child)),
              ),
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          button(tr('Negrita'), Text('B', style: Tx.body(17, weight: FontWeight.w800, color: color)), () => _wrap('**')),
          button(
            tr('Cursiva'),
            Text('I', style: Tx.body(17, weight: FontWeight.w600, color: color).copyWith(fontStyle: FontStyle.italic, fontFamily: 'serif')),
            () => _wrap('*'),
          ),
          button(tr('Viñetas'), Icon(CupertinoIcons.list_bullet, size: 20, color: color), _bullets),
        ]),
        if (widget.showPreview && hasMarks && text.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: Tx.surface2,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Tx.border),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Así se verá'), style: Tx.body(11.5, color: Tx.subtle, weight: FontWeight.w600)),
                const SizedBox(height: 4),
                RichBody(text, style: Tx.body(15.5, height: 1.4)),
              ]),
            ),
          ),
      ],
    );
  }
}
