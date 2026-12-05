import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';

/// Deslizar a la **izquierda** revela «Más» y «Eliminar».
///
/// Importante: el panel deslizante usa [HitTestBehavior.deferToChild] para no
/// comerse los toques de los botones revelados (con `opaque` nunca llegaban).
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
  static const _actionWidth = 80.0;
  static double get _revealWidth => _actionWidth * 2;

  double _offset = 0;
  bool get _open => _offset <= -_actionWidth * 0.55;

  void _snap(double target) {
    if (!mounted) return;
    setState(() => _offset = target);
  }

  void _onDragEnd(DragEndDetails d) {
    final vx = d.primaryVelocity ?? 0;
    if (vx < -400 || _offset < -_actionWidth * 0.45) {
      _snap(-_revealWidth);
    } else {
      _snap(0);
    }
  }

  void _run(VoidCallback action) {
    // Primero la acción (sheet / delete); luego cerrar el swipe.
    action();
    if (mounted) _snap(0);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: SizedBox(
        width: double.infinity,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_open,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _SwipeAction(
                      width: _actionWidth,
                      color: Tx.surface3,
                      icon: CupertinoIcons.ellipsis,
                      label: tr('Más'),
                      onTap: () => _run(widget.onMore),
                    ),
                    _SwipeAction(
                      width: _actionWidth,
                      color: Tx.danger,
                      icon: CupertinoIcons.trash_fill,
                      label: tr('Eliminar'),
                      onTap: () => _run(widget.onDelete),
                    ),
                  ],
                ),
              ),
            ),
            GestureDetector(
              // deferToChild: si el toque cae en la zona revelada (sin hijo),
              // el hit-test sigue a los botones de detrás.
              behavior: HitTestBehavior.deferToChild,
              onHorizontalDragUpdate: (d) {
                setState(() => _offset = (_offset + d.delta.dx).clamp(-_revealWidth, 0.0));
              },
              onHorizontalDragEnd: _onDragEnd,
              onHorizontalDragCancel: () {
                if (!_open) _snap(0);
              },
              child: Transform.translate(
                offset: Offset(_offset, 0),
                // Material transparente: zona tocable a todo el ancho sin tapar el tinte de no leído.
                child: Material(
                  type: MaterialType.transparency,
                  child: widget.child,
                ),
              ),
            ),
          ],
        ),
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
          child: SizedBox.expand(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Colors.white, size: 22),
                const SizedBox(height: 4),
                Text(label, style: Tx.body(11, weight: FontWeight.w700, color: Colors.white), textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
