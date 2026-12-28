import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../core/nav.dart';
import '../core/theme.dart';

import 'emoji_text.dart';
/// Menú de mensaje al mantener pulsado (estilo WhatsApp iOS): fondo borroso, reacciones arriba,
/// la burbuja destacada y un menú contextual compacto alineado al lado del mensaje.
Future<void> showMessageFocusSheet(
  BuildContext context, {
  required String previewTitle,
  required String previewBody,
  required List<SheetAction> actions,
  List<Widget> reactionBar = const [],
  bool mine = false,
  Color? bubbleColor,
  Color? bubbleText,
  Gradient? bubbleGradient,
  String? time,
}) {
  HapticFeedback.mediumImpact();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'message-focus',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (ctx, anim, _) => const SizedBox.shrink(),
    transitionBuilder: (ctx, anim, _, __) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      final pop = CurvedAnimation(parent: anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
      final align = mine ? CrossAxisAlignment.end : CrossAxisAlignment.start;
      final origin = mine ? Alignment.topRight : Alignment.topLeft;
      final fg = bubbleText ?? Tx.text;
      final normal = actions.where((a) => !a.destructive).toList();
      final danger = actions.where((a) => a.destructive).toList();
      return FadeTransition(
        opacity: curved,
        child: Stack(fit: StackFit.expand, children: [
          GestureDetector(
            onTap: () => Navigator.pop(ctx),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(color: Tx.alpha(Colors.black, Tx.isDark ? .45 : .25)),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(builder: (context, box) {
              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.pop(ctx),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: align, children: [
                        if (reactionBar.isNotEmpty)
                          ScaleTransition(
                            scale: Tween(begin: .6, end: 1.0).animate(pop),
                            alignment: mine ? Alignment.bottomRight : Alignment.bottomLeft,
                            child: Material(
                              color: Colors.transparent,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Tx.isDark ? Tx.surface3 : Colors.white,
                                  borderRadius: BorderRadius.circular(28),
                                  boxShadow: [BoxShadow(color: Tx.alpha(Colors.black, .18), blurRadius: 18, offset: const Offset(0, 6))],
                                ),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  for (var i = 0; i < reactionBar.length; i++) _PopIn(delay: 40 + i * 35, child: reactionBar[i]),
                                ]),
                              ),
                            ),
                          ),
                        const SizedBox(height: 10),
                        ScaleTransition(
                          scale: Tween(begin: .94, end: 1.0).animate(curved),
                          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: box.maxWidth * .8),
                            child: Material(
                              color: Colors.transparent,
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(11, 7, 10, 7),
                                decoration: BoxDecoration(
                                  color: bubbleGradient == null ? (bubbleColor ?? (Tx.isDark ? Tx.surface3 : Colors.white)) : null,
                                  gradient: bubbleGradient,
                                  borderRadius: BorderRadius.circular(17),
                                  boxShadow: [BoxShadow(color: Tx.alpha(Colors.black, .2), blurRadius: 16, offset: const Offset(0, 6))],
                                ),
                                child: Wrap(
                                  alignment: WrapAlignment.end,
                                  crossAxisAlignment: WrapCrossAlignment.end,
                                  spacing: 8,
                                  children: [
                                    TxEmojiText(
                                      previewBody.isEmpty ? tr('Adjunto') : previewBody,
                                      maxLines: 10,
                                      overflow: TextOverflow.ellipsis,
                                      style: Tx.body(16, color: fg, height: 1.3),
                                    ),
                                    if (time != null && time.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(time, style: Tx.body(11, color: fg.withAlpha(170))),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        ScaleTransition(
                          scale: Tween(begin: .5, end: 1.0).animate(pop),
                          alignment: origin,
                          child: SizedBox(
                            width: 250,
                            child: Material(
                              color: Colors.transparent,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                                  child: Container(
                                    color: Tx.isDark ? const Color(0xE6252529) : const Color(0xEBF7F7F8),
                                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                                      for (var i = 0; i < normal.length; i++) ...[
                                        if (i > 0) _divider(),
                                        _MenuRow(action: normal[i], onDone: () => Navigator.pop(ctx)),
                                      ],
                                      if (danger.isNotEmpty) ...[
                                        if (normal.isNotEmpty) Container(height: 7, color: Tx.alpha(Colors.black, Tx.isDark ? .35 : .07)),
                                        for (var i = 0; i < danger.length; i++) ...[
                                          if (i > 0) _divider(),
                                          _MenuRow(action: danger[i], onDone: () => Navigator.pop(ctx)),
                                        ],
                                      ],
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              );
            }),
          ),
        ]),
      );
    },
  );
}

Widget _divider() => Container(height: .5, color: Tx.isDark ? Colors.white.withAlpha(28) : Colors.black.withAlpha(30));

class _MenuRow extends StatefulWidget {
  const _MenuRow({required this.action, required this.onDone});

  final SheetAction action;
  final VoidCallback onDone;

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.action;
    final color = a.destructive ? Tx.danger : Tx.text;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onDone();
        a.onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        color: _down ? Tx.alpha(Tx.isDark ? Colors.white : Colors.black, .08) : Colors.transparent,
        child: Row(children: [
          Expanded(
            child: Text(a.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(16, color: color)),
          ),
          const SizedBox(width: 10),
          Icon(a.icon, size: 20, color: color),
        ]),
      ),
    );
  }
}

/// Entrada escalonada de cada reacción.
class _PopIn extends StatefulWidget {
  const _PopIn({required this.delay, required this.child});

  final int delay;
  final Widget child;

  @override
  State<_PopIn> createState() => _PopInState();
}

class _PopInState extends State<_PopIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: CurvedAnimation(parent: _c, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: _c, child: widget.child),
    );
  }
}
