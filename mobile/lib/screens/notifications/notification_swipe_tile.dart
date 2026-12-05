import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Deslizar la notificación a la **izquierda** muestra «Más» y «Eliminar» (sin ⋮ fijo en la fila).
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
  static const _actionWidth = 72.0;
  static double get _revealWidth => _actionWidth * 2;

  double _offset = 0;

  void _snap(double target) => setState(() => _offset = target);

  void _onDragEnd() {
    if (_offset < -40) {
      _snap(-_revealWidth);
    } else {
      _snap(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        children: [
          Positioned.fill(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _SwipeAction(
                  width: _actionWidth,
                  color: Tx.surface3,
                  icon: CupertinoIcons.ellipsis,
                  onTap: () {
                    _snap(0);
                    widget.onMore();
                  },
                ),
                _SwipeAction(
                  width: _actionWidth,
                  color: Tx.danger,
                  icon: CupertinoIcons.trash_fill,
                  onTap: () {
                    _snap(0);
                    widget.onDelete();
                  },
                ),
              ],
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (d) {
              setState(() => _offset = (_offset + d.delta.dx).clamp(-_revealWidth, 0.0));
            },
            onHorizontalDragEnd: (_) => _onDragEnd(),
            onHorizontalDragCancel: () => _snap(0),
            child: Transform.translate(offset: Offset(_offset, 0), child: widget.child),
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
    required this.onTap,
  });

  final double width;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: color,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: width,
            height: double.infinity,
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }
}