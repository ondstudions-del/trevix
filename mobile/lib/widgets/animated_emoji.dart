import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/appearance.dart';
import '../core/emoji_motions.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import '../core/twemoji.dart';
import 'common.dart';
import 'twemoji_emoji.dart';

/// Emoji TREVIX con gesto animado (rebote, onda, giro, fiesta…).
class AnimatedTwemoji extends StatefulWidget {
  const AnimatedTwemoji(
    this.emoji, {
    super.key,
    this.size = 28,
    this.motion,
    this.playing = false,
    this.loop = false,
    this.onTap,
    this.onLongPress,
  });

  final String emoji;
  final double size;
  final EmojiMotion? motion;
  final bool playing;
  final bool loop;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<AnimatedTwemoji> createState() => _AnimatedTwemojiState();
}

class _AnimatedTwemojiState extends State<AnimatedTwemoji> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 720));

  EmojiMotion get _motion => widget.motion ?? EmojiMotions.suggestFor(widget.emoji);

  @override
  void initState() {
    super.initState();
    _syncPlay();
  }

  @override
  void didUpdateWidget(covariant AnimatedTwemoji oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing || oldWidget.loop != widget.loop || oldWidget.motion?.id != widget.motion?.id) {
      _syncPlay();
    }
  }

  void _syncPlay() {
    final reduce = Appearance.instance.reduceMotion;
    if (reduce) {
      _c.value = 0;
      return;
    }
    if (widget.playing || widget.loop) {
      if (widget.loop) {
        _c.repeat();
      } else {
        _c.forward(from: 0);
      }
    } else if (!_c.isAnimating) {
      _c.value = 0;
    }
  }

  Future<void> _playOnce() async {
    if (Appearance.instance.reduceMotion) return;
    HapticFeedback.selectionClick();
    await _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = TwemojiEmoji(widget.emoji, size: widget.size);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () async {
        await _playOnce();
        widget.onTap?.call();
      },
      onLongPress: widget.onLongPress,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Transform(
          alignment: Alignment.center,
          transform: _matrix(_motion.kind, _c.value),
          child: child,
        ),
      ),
    );
  }

  Matrix4 _matrix(EmojiMotionKind kind, double t) {
    final m = Matrix4.identity();
    void scale(double s) => m.scaleByDouble(s, s, 1, 1);
    void move(double x, double y) => m.translateByDouble(x, y, 0, 1);
    switch (kind) {
      case EmojiMotionKind.bounce:
        scale(1 + 0.28 * math.sin(t * math.pi));
        move(0, -6.0 * math.sin(t * math.pi));
      case EmojiMotionKind.wave:
        m.rotateZ(0.35 * math.sin(t * math.pi * 2));
        move(0, -4.0 * math.sin(t * math.pi));
      case EmojiMotionKind.spin:
        m.rotateZ(t * math.pi * 2);
        scale(0.85 + 0.2 * math.sin(t * math.pi));
      case EmojiMotionKind.jump:
        move(0, -18.0 * math.sin(t * math.pi));
        scale(1 + 0.12 * (1 - (2 * t - 1).abs()));
      case EmojiMotionKind.wiggle:
        m.rotateZ(0.45 * math.sin(t * math.pi * 4));
        move(3.0 * math.sin(t * math.pi * 3), 0);
      case EmojiMotionKind.pulse:
        scale(1 + 0.22 * math.sin(t * math.pi * 2));
      case EmojiMotionKind.nod:
        m.rotateX(0.55 * math.sin(t * math.pi * 2));
        move(0, 2.0 * math.sin(t * math.pi * 2));
      case EmojiMotionKind.party:
        m.rotateZ(0.55 * math.sin(t * math.pi * 3));
        move(4.0 * math.sin(t * math.pi * 2), -10.0 * math.sin(t * math.pi));
        scale(1 + 0.18 * math.sin(t * math.pi * 2));
    }
    return m;
  }
}

/// Celda del teclado: press, animación al tocar y gesto largo para elegir motion.
class EmojiKeyCell extends StatefulWidget {
  const EmojiKeyCell({
    super.key,
    required this.emoji,
    required this.onPick,
    this.onLongPick,
    this.size = 30,
  });

  final String emoji;
  final ValueChanged<String> onPick;
  final void Function(String emoji, EmojiMotion motion)? onLongPick;
  final double size;

  @override
  State<EmojiKeyCell> createState() => _EmojiKeyCellState();
}

class _EmojiKeyCellState extends State<EmojiKeyCell> with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 140));
  late final AnimationController _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  EmojiMotion? _playMotion;

  @override
  void dispose() {
    _press.dispose();
    _pop.dispose();
    super.dispose();
  }

  Future<void> _tap() async {
    if (!TwemojiCatalog.isAllowed(widget.emoji)) return;
    HapticFeedback.selectionClick();
    final motion = EmojiMotions.suggestFor(widget.emoji);
    setState(() => _playMotion = motion);
    if (!Appearance.instance.reduceMotion) {
      await _pop.forward(from: 0);
    }
    widget.onPick(widget.emoji);
  }

  void _long() {
    HapticFeedback.mediumImpact();
    if (widget.onLongPick != null) {
      widget.onLongPick!(widget.emoji, EmojiMotions.suggestFor(widget.emoji));
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _press.forward(),
      onTapUp: (_) => _press.reverse(),
      onTapCancel: () => _press.reverse(),
      onTap: _tap,
      onLongPress: _long,
      child: AnimatedBuilder(
        animation: Listenable.merge([_press, _pop]),
        builder: (_, __) {
          final press = Curves.easeOut.transform(_press.value);
          final t = _pop.value;
          final motion = _playMotion ?? EmojiMotions.suggestFor(widget.emoji);
          var scale = 1.0 - press * 0.12;
          if (t > 0 && t < 1) {
            scale *= 1 + 0.22 * math.sin(t * math.pi);
          }
          return Transform.scale(
            scale: scale,
            child: Transform(
              alignment: Alignment.center,
              transform: t > 0 && t < 1 ? _gestureMatrix(motion.kind, t) : Matrix4.identity(),
              child: Center(child: TwemojiEmoji(widget.emoji, size: widget.size)),
            ),
          );
        },
      ),
    );
  }

  Matrix4 _gestureMatrix(EmojiMotionKind kind, double t) {
    final m = Matrix4.identity();
    void move(double x, double y) => m.translateByDouble(x, y, 0, 1);
    switch (kind) {
      case EmojiMotionKind.wave:
        m.rotateZ(0.4 * math.sin(t * math.pi * 2));
      case EmojiMotionKind.wiggle:
        m.rotateZ(0.5 * math.sin(t * math.pi * 3));
      case EmojiMotionKind.spin:
        m.rotateZ(t * math.pi * 2);
      case EmojiMotionKind.jump:
        move(0, -10.0 * math.sin(t * math.pi));
      case EmojiMotionKind.pulse:
        break;
      case EmojiMotionKind.nod:
        m.rotateX(0.4 * math.sin(t * math.pi * 2));
      case EmojiMotionKind.party:
        m.rotateZ(0.5 * math.sin(t * math.pi * 3));
        move(2.0 * math.sin(t * math.pi * 2), -6.0 * math.sin(t * math.pi));
      case EmojiMotionKind.bounce:
        move(0, -8.0 * math.sin(t * math.pi));
    }
    return m;
  }
}

/// Hoja para elegir el gesto del emoji (como el picker de emotes).
Future<EmojiMotion?> showEmojiMotionPicker(BuildContext context, String emoji) {
  return showModalBottomSheet<EmojiMotion>(
    context: context,
    backgroundColor: Tx.surface1,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Tx.radiusLg))),
    builder: (ctx) => _EmojiMotionSheet(emoji: emoji),
  );
}

class _EmojiMotionSheet extends StatefulWidget {
  const _EmojiMotionSheet({required this.emoji});

  final String emoji;

  @override
  State<_EmojiMotionSheet> createState() => _EmojiMotionSheetState();
}

class _EmojiMotionSheetState extends State<_EmojiMotionSheet> {
  late EmojiMotion _selected = EmojiMotions.suggestFor(widget.emoji);

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Tx.borderStrong, borderRadius: BorderRadius.circular(99))),
          const SizedBox(height: 14),
          Text(tr('Elige un gesto'), style: Tx.display(18, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(tr('Como los emotes: el emoji se anima al enviarlo.'), style: Tx.body(13.5, color: Tx.muted)),
          const SizedBox(height: 16),
          Container(
            height: 140,
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: Tx.brandSoft,
              borderRadius: BorderRadius.circular(Tx.radiusLg),
              border: Border.all(color: Tx.border),
            ),
            child: Center(
              child: AnimatedTwemoji(
                widget.emoji,
                size: 72,
                motion: _selected,
                loop: true,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final m in EmojiMotions.all)
                InkWell(
                  onTap: () => setState(() => _selected = m),
                  borderRadius: BorderRadius.circular(20),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: _selected.id == m.id ? Tx.brand : null,
                      color: _selected.id == m.id ? null : Tx.surface3,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _selected.id == m.id ? Colors.transparent : Tx.border),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      TwemojiEmoji(m.emoji, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        m.label,
                        style: Tx.body(13, weight: FontWeight.w700, color: _selected.id == m.id ? Colors.white : Tx.text),
                      ),
                    ]),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          GradientButton(
            label: tr('Usar {motion}', {'motion': _selected.label}),
            onPressed: () => Navigator.pop(context, _selected),
            height: 48,
          ),
        ],
      ),
    );
  }
}
