import 'dart:async';

import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../core/pet_emote_assets.dart';
import '../core/pet_emote_glyphs.dart';
import '../core/pet_emote_motions.dart';
import '../core/pet_model_cache.dart';
import '../core/theme.dart';
import 'emoji_text.dart';

/// GLB local vía HTTP + clip de animación del modelo (Gobkit).
class PetEmoteModelView extends StatefulWidget {
  const PetEmoteModelView({
    super.key,
    required this.emoteKey,
    this.height = 120,
    this.pack,
    this.seasonal = false,
    this.autoRotate = false,
    this.borderRadius,
    this.animationName,
    this.motionId,
  });

  final String emoteKey;
  final double height;
  final String? pack;
  final bool seasonal;
  final bool autoRotate;
  final BorderRadius? borderRadius;
  final String? animationName;
  final String? motionId;

  @override
  State<PetEmoteModelView> createState() => _PetEmoteModelViewState();
}

class _PetEmoteModelViewState extends State<PetEmoteModelView> {
  String? _src;
  bool _loading = true;

  String get _clip => PetEmoteMotions.clipFor(
        pack: widget.pack,
        motionId: widget.motionId,
        clipHint: widget.animationName,
      );

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant PetEmoteModelView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.emoteKey != widget.emoteKey) {
      unawaited(_load());
    } else if (oldWidget.animationName != widget.animationName ||
        oldWidget.motionId != widget.motionId ||
        oldWidget.pack != widget.pack) {
      setState(() {});
    }
  }

  Future<void> _load() async {
    setState(() {
      _src = null;
      _loading = true;
    });
    unawaited(PetEmoteAssets.ensureKey(widget.emoteKey));
    final url = await PetModelCache.resolveEmoteUrl(widget.emoteKey);
    if (!mounted) return;
    setState(() {
      _src = url;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = _src != null && !_loading;
    final radius = widget.borderRadius ?? const BorderRadius.vertical(top: Radius.circular(14));
    final bg = _thumbGradient(widget.pack, widget.seasonal);
    final clip = _clip;
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: bg),
          child: Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [
              AnimatedOpacity(
                opacity: ready ? 0 : 1,
                duration: const Duration(milliseconds: 220),
                child: Text(
                  petEmoteGlyph(widget.emoteKey),
                  style: emojiGlyphStyle(fontSize: widget.height * 0.4),
                  textAlign: TextAlign.center,
                ),
              ),
              if (_src != null)
                AnimatedOpacity(
                  opacity: ready ? 1 : 0,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  child: IgnorePointer(
                    child: ModelViewer(
                      key: ValueKey('emote-${widget.emoteKey}-$clip-${_src!}'),
                      src: _src!,
                      alt: widget.emoteKey,
                      animationName: clip,
                      autoPlay: true,
                      autoRotate: widget.autoRotate,
                      cameraControls: false,
                      disableZoom: true,
                      backgroundColor: Colors.transparent,
                      interactionPrompt: InteractionPrompt.none,
                      loading: Loading.lazy,
                      debugLogging: false,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static Gradient _thumbGradient(String? pack, bool seasonal) {
    if (seasonal) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Tx.alpha(const Color(0xFFB91C1C), .22), Tx.alpha(Tx.purple, .18)],
      );
    }
    return switch (pack) {
      'gobkit-dino' => LinearGradient(
          colors: [Tx.alpha(const Color(0xFF065F46), .25), Tx.alpha(Tx.surface4, .9)],
        ),
      'gobkit-animal013' => LinearGradient(
          colors: [Tx.alpha(Tx.cyan, .2), Tx.alpha(Tx.surface4, .9)],
        ),
      _ => Tx.brandSoft,
    };
  }
}
