import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'emoji_text.dart';
import 'twemoji_emoji.dart';

/// Emoji grande con entrada elástica (mensajes solo emoji).
class ChatBigEmoji extends StatefulWidget {
  const ChatBigEmoji({super.key, required this.text, this.style});

  final String text;
  final TextStyle? style;

  @override
  State<ChatBigEmoji> createState() => _ChatBigEmojiState();
}

class _ChatBigEmojiState extends State<ChatBigEmoji> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 640));
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.55, end: 1.14).chain(CurveTween(curve: Curves.easeOutBack)), weight: 58),
    TweenSequenceItem(tween: Tween(begin: 1.14, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 42),
  ]).animate(_c);
  late final Animation<double> _spin = Tween<double>(begin: -0.08, end: 0).chain(CurveTween(curve: Curves.easeOutCubic)).animate(_c);

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Transform.rotate(angle: _spin.value, child: child),
      child: ScaleTransition(
        scale: _scale,
        child: Text.rich(
          TextSpan(
            style: widget.style ?? const TextStyle(fontSize: 44, height: 1.1),
            children: emojiSpans(widget.text, style: widget.style ?? const TextStyle(fontSize: 44, height: 1.1)),
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

/// Entrada suave al enviar (estilo WhatsApp iOS).
class ChatBubbleEntrance extends StatefulWidget {
  const ChatBubbleEntrance({super.key, required this.animate, required this.child, this.mine = false});

  final bool animate;
  final bool mine;
  final Widget child;

  @override
  State<ChatBubbleEntrance> createState() => _ChatBubbleEntranceState();
}

class _ChatBubbleEntranceState extends State<ChatBubbleEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 340));
  late final Animation<double> _slide =
      Tween(begin: 14.0, end: 0.0).chain(CurveTween(curve: Curves.easeOutCubic)).animate(_c);
  late final Animation<double> _opacity = Tween(begin: 0.0, end: 1.0).chain(CurveTween(curve: Curves.easeOut)).animate(_c);
  late final Animation<double> _scale = Tween(begin: 0.94, end: 1.0).chain(CurveTween(curve: Curves.easeOutBack)).animate(_c);

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.forward();
    else _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.animate) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Opacity(
        opacity: _opacity.value,
        child: Transform.translate(
          offset: Offset(0, _slide.value),
          child: Transform.scale(
            scale: _scale.value,
            alignment: widget.mine ? Alignment.bottomRight : Alignment.bottomLeft,
            child: child,
          ),
        ),
      ),
      child: widget.child,
    );
  }
}

/// Partículas breves al reaccionar (doble toque o barra de reacciones).
void showReactionBurst(BuildContext context, String emoji) {
  HapticFeedback.mediumImpact();
  final overlay = Overlay.of(context);
  late OverlayEntry entry;
  final rnd = math.Random();
  final specs = List.generate(6, (i) => (angle: rnd.nextDouble() * math.pi * 2, dist: 40.0 + rnd.nextDouble() * 36, spin: rnd.nextDouble() * .4 - .2));
  entry = OverlayEntry(
    builder: (ctx) => _ReactionBurstLayer(emoji: emoji, specs: specs, onDone: () {
      entry.remove();
    }),
  );
  overlay.insert(entry);
}

class _ReactionBurstLayer extends StatefulWidget {
  const _ReactionBurstLayer({required this.emoji, required this.specs, required this.onDone});

  final String emoji;
  final List<({double angle, double dist, double spin})> specs;
  final VoidCallback onDone;

  @override
  State<_ReactionBurstLayer> createState() => _ReactionBurstLayerState();
}

class _ReactionBurstLayerState extends State<_ReactionBurstLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 720));

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final center = Offset(MediaQuery.sizeOf(context).width / 2, MediaQuery.sizeOf(context).height * .42);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = Curves.easeOutCubic.transform(_c.value);
          final fade = (1 - _c.value).clamp(0.0, 1.0);
          return Stack(children: [
            Positioned(
              left: center.dx - 26,
              top: center.dy - 26,
              child: Opacity(
                opacity: fade,
                child: Transform.scale(
                  scale: 0.6 + t * 0.55,
                  child: TwemojiEmoji(widget.emoji, size: 52),
                ),
              ),
            ),
            for (final s in widget.specs)
              Positioned(
                left: center.dx + math.cos(s.angle) * s.dist * t - 12,
                top: center.dy + math.sin(s.angle) * s.dist * t - 28 * t - 12,
                child: Opacity(
                  opacity: fade,
                  child: Transform.rotate(
                    angle: s.spin * t,
                    child: Transform.scale(
                      scale: 0.35 + (1 - t) * 0.25,
                      child: TwemojiEmoji(widget.emoji, size: 28),
                    ),
                  ),
                ),
              ),
          ]);
        },
      ),
    );
  }
}