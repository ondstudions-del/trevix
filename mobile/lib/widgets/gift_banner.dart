import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'gif_picker.dart';

/// Banner elegante al enviar o recibir un regalo (overlay con animación).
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
        entry.remove();
      },
    ),
  );
  overlay.insert(entry);
  await Future<void>.delayed(const Duration(milliseconds: 2800));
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
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
  late final AnimationController _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void initState() {
    super.initState();
    _in.forward();
    Future<void>.delayed(const Duration(milliseconds: 2200), () async {
      if (!mounted) return;
      await _out.forward();
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _in.dispose();
    _pulse.dispose();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slide = Tween<Offset>(begin: const Offset(0, -0.35), end: Offset.zero).animate(CurvedAnimation(parent: _in, curve: Curves.easeOutBack));
    final fadeIn = CurvedAnimation(parent: _in, curve: Curves.easeOut);
    final fadeOut = Tween<double>(begin: 1, end: 0).animate(CurvedAnimation(parent: _out, curve: Curves.easeIn));
    final scale = Tween<double>(begin: 0.92, end: 1).animate(CurvedAnimation(parent: _in, curve: Curves.easeOutBack));
    final glow = Tween<double>(begin: 0.35, end: 0.7).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut));

    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: FadeTransition(
              opacity: fadeOut,
              child: FadeTransition(
                opacity: fadeIn,
                child: SlideTransition(
                  position: slide,
                  child: ScaleTransition(
                    scale: scale,
                    child: AnimatedBuilder(
                      animation: glow,
                      builder: (_, child) => Container(
                        constraints: const BoxConstraints(maxWidth: 420),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color.lerp(const Color(0xFF1A1028), Tx.purple, 0.35)!,
                              Color.lerp(const Color(0xFF0F172A), Tx.blue, 0.28)!,
                            ],
                          ),
                          border: Border.all(color: Tx.alpha(Tx.purple500, 0.45 + glow.value * 0.2)),
                          boxShadow: [
                            BoxShadow(color: Tx.alpha(Tx.purple, 0.22 + glow.value * 0.2), blurRadius: 28, offset: const Offset(0, 12)),
                          ],
                        ),
                        padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
                        child: child,
                      ),
                      child: Row(children: [
                        Stack(alignment: Alignment.center, children: [
                          Transform.rotate(
                            angle: math.pi / 18,
                            child: Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: Tx.brandSoft,
                                boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .4), blurRadius: 16)],
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 56,
                            height: 56,
                            child: GifView(gif: widget.gift.media, maxWidth: 56, maxHeight: 56),
                          ),
                        ]),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            Row(children: [
                              Icon(widget.received ? CupertinoIcons.heart_fill : CupertinoIcons.gift_fill, size: 14, color: Tx.like),
                              const SizedBox(width: 5),
                              Expanded(child: Text(widget.title, style: Tx.display(15, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
                            ]),
                            const SizedBox(height: 3),
                            Text(widget.subtitle, style: Tx.body(13, color: Colors.white70), maxLines: 2, overflow: TextOverflow.ellipsis),
                            if (widget.priceLabel != null && widget.priceLabel!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  color: Colors.white.withValues(alpha: 0.12),
                                ),
                                child: Text(widget.priceLabel!, style: Tx.body(12, weight: FontWeight.w700, color: Colors.white)),
                              ),
                            ],
                          ]),
                        ),
                      ]),
                    ),
                  ),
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
        Text(gift.name, textAlign: TextAlign.center, style: Tx.body(compact ? 13 : 14.5, weight: FontWeight.w700)),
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
