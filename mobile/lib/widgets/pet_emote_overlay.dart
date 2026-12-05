import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../core/i18n.dart';
import '../core/pet_emote_assets.dart';
import '../core/pet_emote_motions.dart';
import '../core/pet_model_cache.dart';
import '../core/theme.dart';

final Set<int> playedPetEmoteOverlays = {};

/// Overlay corto al enviar/recibir un emote 3D (autoplay una vez por mensaje).
Future<void> showPetEmoteOverlay(
  BuildContext context, {
  required int messageId,
  required String emoteKey,
  required String title,
  bool received = false,
  String? animationName,
  String? motionId,
  String? pack,
}) async {
  if (playedPetEmoteOverlays.contains(messageId)) return;
  playedPetEmoteOverlays.add(messageId);
  await PetEmoteAssets.ensureKey(emoteKey);
  final src = await PetModelCache.resolveEmoteUrl(emoteKey);
  if (!context.mounted || src == null) return;
  final clip = PetEmoteMotions.clipFor(pack: pack, motionId: motionId, clipHint: animationName);
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => _PetEmoteOverlay(
      src: src,
      title: title,
      clip: clip,
      received: received,
      onDone: () {
        try {
          entry.remove();
        } catch (_) {}
      },
    ),
  );
  overlay.insert(entry);
  await Future<void>.delayed(const Duration(milliseconds: 3200));
  try {
    entry.remove();
  } catch (_) {}
}

class _PetEmoteOverlay extends StatefulWidget {
  const _PetEmoteOverlay({
    required this.src,
    required this.title,
    required this.clip,
    required this.onDone,
    this.received = false,
  });

  final String src;
  final String title;
  final String clip;
  final bool received;
  final VoidCallback onDone;

  @override
  State<_PetEmoteOverlay> createState() => _PetEmoteOverlayState();
}

class _PetEmoteOverlayState extends State<_PetEmoteOverlay> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final AnimationController _bounce = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  late final AnimationController _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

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
    _bounce.dispose();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Material(
        color: Colors.transparent,
        child: FadeTransition(
          opacity: Tween<double>(begin: 0, end: 1).animate(CurvedAnimation(parent: _in, curve: Curves.easeOutCubic)),
          child: Container(
            color: Tx.scrim,
            alignment: Alignment.center,
            child: AnimatedBuilder(
              animation: _bounce,
              builder: (context, child) {
                final s = 1 + _bounce.value * 0.06;
                return Transform.scale(scale: s, child: child);
              },
              child: Container(
                width: math.min(280, MediaQuery.sizeOf(context).width - 48),
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
                decoration: BoxDecoration(
                  color: Tx.surface2,
                  borderRadius: BorderRadius.circular(Tx.radiusLg),
                  border: Border.all(color: Tx.alpha(Tx.purple500, .35)),
                  boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .35), blurRadius: 28, offset: const Offset(0, 12))],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.received ? tr('Emote de mascota') : tr('¡Emote enviado!'),
                      style: Tx.body(13, weight: FontWeight.w700, color: Tx.muted),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 160,
                      child: IgnorePointer(
                        child: ModelViewer(
                          key: ValueKey('overlay-${widget.clip}-${widget.src}'),
                          src: widget.src,
                          alt: widget.title,
                          animationName: widget.clip,
                          autoPlay: true,
                          autoRotate: false,
                          cameraControls: false,
                          disableZoom: true,
                          backgroundColor: Colors.transparent,
                          interactionPrompt: InteractionPrompt.none,
                          loading: Loading.lazy,
                          debugLogging: false,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(widget.title, textAlign: TextAlign.center, style: Tx.display(17, weight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
