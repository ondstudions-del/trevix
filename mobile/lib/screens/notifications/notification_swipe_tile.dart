import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';

/// Deslizar a la **izquierda** revela «Más» y «Eliminar». El fondo opaco evita que se vean a medias.
class NotificationSwipeTile extends StatefulWidget {
  const NotificationSwipeTile({
    super.key,
    required this.child,
    required this.onDelete,
    required this.onMore,
  });

  final Widget child;
  final VoidCallback onDelete;
  final VoidCallback onMore;

  @override
  State<NotificationSwipeTile> createState() => _NotificationSwipeTileState();
}

class _NotificationSwipeTileState extends State<NotificationSwipeTile> {
  static const _actionWidth = 76.0;
  static double get _revealWidth => _actionWidth * 2;

  double _offset = 0;

  void _snap(double target) {
    if (!mounted) return;
    setState(() => _offset = target);
  }

  void _onDragEnd() {
    if (_offset < -_actionWidth * 0.45) {
      _snap(-_revealWidth);
    } else {
      _snap(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = _offset < -1;
    return ClipRect(
      child: Stack(
        children: [
          if (open)
            Positioned.fill(
              child: ColoredBox(
                color: Tx.bg,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _SwipeAction(
                      width: _actionWidth,
                      color: Tx.surface3,
                      icon: CupertinoIcons.ellipsis,
                      label: tr('Más'),
                      onTap: () {
                        _snap(0);
                        widget.onMore();
                      },
                    ),
                    _SwipeAction(
                      width: _actionWidth,
                      color: Tx.danger,
                      icon: CupertinoIcons.trash_fill,
                      label: tr('Eliminar'),
                      onTap: () {
                        _snap(0);
                        widget.onDelete();
                      },
                    ),
                  ],
                ),
              ),
            ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (d) {
              setState(() => _offset = (_offset + d.delta.dx).clamp(-_revealWidth, 0.0));
            },
            onHorizontalDragEnd: (_) => _onDragEnd(),
            onHorizontalDragCancel: () => _snap(0),
            child: Transform.translate(
              offset: Offset(_offset, 0),
              child: SizedBox(width: double.infinity, child: widget.child),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwipeAction extends StatelessWidget {
  const _SwipeAction({
    required this.width,
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final double width;
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: color,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 22),
              const SizedBox(height: 4),
              Text(label, style: Tx.body(11, weight: FontWeight.w600, color: Colors.white), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
