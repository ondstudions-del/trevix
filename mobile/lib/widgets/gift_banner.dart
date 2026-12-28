import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'gif_picker.dart';

import 'emoji_text.dart';
/// Banner elegante al enviar o recibir un regalo (overlay centrado con animación).
Future<void> showGiftBanner(
  BuildContext context, {
  required String title,
  required String subtitle,
  required GiftItem gift,
  String? priceLabel,
  bool received = false,
}) async {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => _GiftBannerOverlay(
      title: title,
      subtitle: subtitle,
      gift: gift,
      priceLabel: priceLabel,
      received: received,
      onDone: () {
        try {
          entry.remove();
        } catch (_) {}
      },
    ),
  );
  overlay.insert(entry);
  await Future<void>.delayed(const Duration(milliseconds: 3400));
  try {
    entry.remove();
  } catch (_) {}
}

class _GiftBannerOverlay extends StatefulWidget {
  const _GiftBannerOverlay({
    required this.title,
    required this.subtitle,
    required this.gift,
    required this.onDone,
    this.priceLabel,
    this.received = false,
  });

  final String title;
  final String subtitle;
  final GiftItem gift;
  final String? priceLabel;
  final bool received;
  final VoidCallback onDone;

  @override
  State<_GiftBannerOverlay> createState() => _GiftBannerOverlayState();
}

class _GiftBannerOverlayState extends State<_GiftBannerOverlay> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 4800))..repeat();
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
  late final AnimationController _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    _in.forward();
    Future<void>.delayed(const Duration(milliseconds: 2700), () async {
      if (!mounted) return;
      await _out.forward();
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    _pulse.dispose();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appear = CurvedAnimation(parent: _in, curve: Curves.easeOutCubic);
    final scale = Tween<double>(begin: 0.72, end: 1).animate(CurvedAnimation(parent: _in, curve: Curves.easeOutBack));
    final fadeOut = Tween<double>(begin: 1, end: 0).animate(CurvedAnimation(parent: _out, curve: Curves.easeIn));
    final glow = Tween<double>(begin: 0.25, end: 0.55).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut));
    final thanks = widget.received
        ? tr('Gracias por este detalle')
        : tr('¡Qué detalle tan bonito!');

    return IgnorePointer(
      child: Material(
        color: Colors.transparent,
        child: FadeTransition(
          opacity: fadeOut,
          child: FadeTransition(
            opacity: appear,
            child: Container(
              color: Colors.black.withValues(alpha: 0.42),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: ScaleTransition(
                scale: scale,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_spin, glow]),
                  builder: (_, __) {
                    return Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        for (var i = 0; i < 8; i++)
                          Transform.rotate(
                            angle: _spin.value * math.pi * 2 + (i * math.pi / 4),
                            child: Transform.translate(
                              offset: Offset(0, -118 - glow.value * 10),
                              child: Opacity(
                                opacity: 0.35 + glow.value * 0.35,
                                child: Icon(
                                  i.isEven ? CupertinoIcons.sparkles : CupertinoIcons.heart_fill,
                                  size: i.isEven ? 14 : 11,
                                  color: i.isEven ? const Color(0xFFFBBF24) : Tx.like,
                                ),
                              ),
                            ),
                          ),
                        Container(
                          constraints: const BoxConstraints(maxWidth: 340),
                          padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(28),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                const Color(0xFF1B1229),
                                Color.lerp(const Color(0xFF121826), Tx.purple, 0.45)!,
                                Color.lerp(const Color(0xFF0B1220), Tx.blue, 0.35)!,
                              ],
                            ),
                            border: Border.all(color: Tx.alpha(Colors.white, 0.14 + glow.value * 0.12)),
                            boxShadow: [
                              BoxShadow(color: Tx.alpha(Tx.purple, 0.35 + glow.value * 0.2), blurRadius: 36, offset: const Offset(0, 16)),
                              BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10)),
                            ],
                          ),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: Colors.white.withValues(alpha: 0.1),
                              ),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(widget.received ? CupertinoIcons.heart_fill : CupertinoIcons.gift_fill, size: 13, color: widget.received ? Tx.like : const Color(0xFFFBBF24)),
                                const SizedBox(width: 6),
                                Text(
                                  widget.received ? tr('Regalo recibido') : tr('Regalo enviado'),
                                  style: Tx.body(12, weight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.9)),
                                ),
                              ]),
                            ),
                            const SizedBox(height: 18),
                            Container(
                              width: 116,
                              height: 116,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: Tx.brandSoft,
                                boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, 0.45), blurRadius: 22, offset: const Offset(0, 8))],
                              ),
                              alignment: Alignment.center,
                              child: SizedBox(
                                width: 88,
                                height: 88,
                                child: GifView(gif: widget.gift.media, maxWidth: 88, maxHeight: 88),
                              ),
                            ),
                            const SizedBox(height: 16),
                            TxEmojiText(widget.gift.name, textAlign: TextAlign.center, style: Tx.display(20, color: Colors.white)),
                            if (widget.priceLabel != null && widget.priceLabel!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(widget.priceLabel!, style: Tx.body(13.5, weight: FontWeight.w700, color: const Color(0xFFFBBF24))),
                            ],
                            const SizedBox(height: 12),
                            Text(widget.title, textAlign: TextAlign.center, style: Tx.body(15.5, weight: FontWeight.w700, color: Colors.white)),
                            const SizedBox(height: 4),
                            Text(widget.subtitle, textAlign: TextAlign.center, style: Tx.body(13.5, color: Colors.white70, height: 1.35)),
                            const SizedBox(height: 14),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                gradient: LinearGradient(
                                  colors: [Tx.alpha(Tx.purple, 0.35), Tx.alpha(Tx.blue, 0.22)],
                                ),
                                border: Border.all(color: Tx.alpha(Colors.white, 0.12)),
                              ),
                              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(CupertinoIcons.heart_fill, size: 15, color: Tx.like),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(thanks, textAlign: TextAlign.center, style: Tx.body(13.5, weight: FontWeight.w700, color: Colors.white)),
                                ),
                              ]),
                            ),
                          ]),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tarjeta compacta de regalo (comentarios / chat): sticker, nombre y costo.
class GiftMediaCard extends StatelessWidget {
  const GiftMediaCard({super.key, required this.gift, this.price, this.compact = false});

  final GiftItem gift;
  final Money? price;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final label = price?.formatted;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: EdgeInsets.all(compact ? 8 : 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Tx.alpha(Tx.purple, .16), Tx.alpha(Tx.blue, .10)],
        ),
        border: Border.all(color: Tx.alpha(Tx.purple500, .28)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        GifView(gif: gift.media, maxWidth: compact ? 110 : 140, maxHeight: compact ? 110 : 140),
        const SizedBox(height: 6),
        TxEmojiText(gift.name, textAlign: TextAlign.center, style: Tx.body(compact ? 13 : 14.5, weight: FontWeight.w700)),
        if (label != null && label.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(label, style: Tx.body(12, weight: FontWeight.w600, color: Tx.accent)),
        ],
        const SizedBox(height: 2),
        Text(
          gift.kind == 'gif' ? tr('GIF') : tr('Sticker'),
          style: Tx.body(11, color: Tx.subtle),
        ),
      ]),
    );
  }
}
