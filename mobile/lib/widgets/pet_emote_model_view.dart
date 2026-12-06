import 'dart:async';

import 'package:flutter/material.dart';

import '../core/pet_emote_assets.dart';
import '../core/pet_emote_motions.dart';
import '../core/pet_model_cache.dart';
import '../core/pet_model_viewer.dart';
import 'pet_emote_thumb.dart';

/// Emote 3D en vivo (GLB local vía HTTP + clip) sobre la escena temática del emote.
/// Mientras carga el modelo se ve el póster (sin emojis).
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
  bool _posterGone = false;
  Timer? _fade;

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
  void dispose() {
    _fade?.cancel();
    super.dispose();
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
    _fade?.cancel();
    if (mounted) {
      setState(() {
        _src = null;
        _loading = true;
        _posterGone = false;
      });
    }
    unawaited(PetEmoteAssets.ensurePoster(widget.emoteKey));
    await PetEmoteAssets.ensureKey(widget.emoteKey);
    final url = await PetModelCache.resolveEmoteUrl(widget.emoteKey);
    if (!mounted) return;
    setState(() {
      _src = url;
      _loading = false;
    });
    // El WebView tarda en pintar el primer frame: se desvanece el póster después.
    _fade = Timer(const Duration(milliseconds: 1300), () {
      if (mounted) setState(() => _posterGone = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = _src != null && !_loading;
    final radius = widget.borderRadius ?? const BorderRadius.vertical(top: Radius.circular(14));
    final clip = _clip;
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: radius,
        clipBehavior: Clip.hardEdge,
        child: Stack(
          fit: StackFit.expand,
          alignment: Alignment.center,
          children: [
            PetEmotePoster(emoteKey: widget.emoteKey, pack: widget.pack, seasonal: widget.seasonal, backdrop: true),
            if (_src != null && ready)
              IgnorePointer(
                child: buildPetModelViewer(
                  key: ValueKey('emote-${widget.emoteKey}-$clip-${_src!}'),
                  src: _src!,
                  alt: widget.emoteKey,
                  animationName: clip,
                  autoPlay: true,
                  autoRotate: widget.autoRotate,
                  cameraControls: false,
                ),
              ),
            IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 380),
                opacity: _posterGone ? 0 : 1,
                child: PetEmotePoster(emoteKey: widget.emoteKey, pack: widget.pack, seasonal: widget.seasonal),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
