import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import 'styled_body_controller.dart';

/// Negrita, cursiva y viñetas aplicadas al instante en el texto (sin asteriscos ni vista previa).
class FormatBar extends StatefulWidget {
  const FormatBar({super.key, required this.controller, this.focusNode, this.color});

  final StyledBodyController controller;
  final FocusNode? focusNode;
  final Color? color;

  @override
  State<FormatBar> createState() => _FormatBarState();
}

class _FormatBarState extends State<FormatBar> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
  }

  @override
  void didUpdateWidget(covariant FormatBar old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_refresh);
      widget.controller.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _run(VoidCallback action) {
    HapticFeedback.selectionClick();
    action();
    widget.focusNode?.requestFocus();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Tx.muted;
    final c = widget.controller;
    Widget button(String label, Widget child, VoidCallback onTap, {bool active = false}) => Tooltip(
          message: label,
          child: Semantics(
            button: true,
            label: label,
            child: Material(
              color: active ? Tx.alpha(Tx.purple500, .18) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: () => _run(onTap),
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(width: 40, height: 36, child: Center(child: child)),
              ),
            ),
          ),
        );
    return Row(children: [
      button(
        tr('Negrita'),
        Text('B', style: Tx.body(17, weight: FontWeight.w800, color: c.typingBold ? Tx.purple500 : color)),
        c.toggleBold,
        active: c.typingBold,
      ),
      button(
        tr('Cursiva'),
        Text(
          'I',
          style: Tx.body(17, weight: FontWeight.w600, color: c.typingItalic ? Tx.purple500 : color)
              .copyWith(fontStyle: FontStyle.italic, fontFamily: 'serif'),
        ),
        c.toggleItalic,
        active: c.typingItalic,
      ),
      button(tr('Viñetas'), Icon(CupertinoIcons.list_bullet, size: 20, color: color), c.toggleBullets),
    ]);
  }
}
