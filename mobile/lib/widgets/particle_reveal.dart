import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/appearance.dart';
import '../core/haptics.dart';
import '../core/theme.dart';

/// Contenido oculto: partículas del propio texto o la imagen, en movimiento.
/// Un toque las abre y muestra el contenido.
class ParticleReveal extends StatefulWidget {
  const ParticleReveal({super.key, required this.child, required this.onReveal});

  final Widget child;
  final VoidCallback onReveal;

  @override
  State<ParticleReveal> createState() => _ParticleRevealState();
}

class _ParticleRevealState extends State<ParticleReveal> with TickerProviderStateMixin {
  final _shot = GlobalKey();
  late final AnimationController _focus = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final AnimationController _drift = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  ui.Image? _image;
  bool _capturing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Appearance.motionReduced(context)) {
      _drift.stop();
    } else if (!_drift.isAnimating && _focus.value == 0) {
      _drift.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant ParticleReveal old) {
    super.didUpdateWidget(old);
    if (old.child != widget.child) {
      _image?.dispose();
      _image = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _drift.dispose();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _capture([int attempt = 0]) async {
    if (!mounted || _capturing || _image != null) return;
    final box = _shot.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary || !box.hasSize || box.size.isEmpty) {
      if (attempt < 6) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _capture(attempt + 1));
      }
      return;
    }
    _capturing = true;
    try {
      final image = await box.toImage(pixelRatio: 0.48);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => _image = image);
    } catch (_) {
      // Si la captura falla, el desenfoque de respaldo sigue tapando el contenido.
    } finally {
      _capturing = false;
    }
  }

  Future<void> _reveal() async {
    TxHaptic.light();
    _drift.stop();
    if (!Appearance.motionReduced(context)) {
      await _focus.forward();
    }
    if (mounted) widget.onReveal();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = Appearance.motionReduced(context);
    final dark = Tx.isDark;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _reveal,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(children: [
          RepaintBoundary(
            key: _shot,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: _image == null ? 28 : 0.01, sigmaY: _image == null ? 28 : 0.01),
              child: Opacity(
                opacity: _image == null ? 1 : _focus.value,
                child: IgnorePointer(child: widget.child),
              ),
            ),
          ),
          if (_image != null)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: Listenable.merge([_focus, _drift]),
                builder: (context, _) => CustomPaint(
                  painter: _ParticlePainter(
                    image: _image!,
                    progress: reduced ? 0 : _focus.value,
                    drift: reduced ? 0 : _drift.value,
                    dark: dark,
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class _ParticlePainter extends CustomPainter {
  _ParticlePainter({required this.image, required this.progress, required this.drift, required this.dark});

  final ui.Image image;
  final double progress;
  final double drift;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final veil = (1 - progress).clamp(0.0, 1.0);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = dark ? Color.fromRGBO(9, 9, 11, 0.42 * veil) : Color.fromRGBO(28, 28, 34, 0.28 * veil),
    );
    final paint = Paint()..filterQuality = FilterQuality.none;
    final cols = image.width;
    final rows = image.height;
    if (cols <= 0 || rows <= 0) return;
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    final spread = 1 + progress * 10;
    final alpha = veil;
    paint.color = Color.fromRGBO(255, 255, 255, alpha);
    final wave = drift * math.pi * 2;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final jitter = ((x * 17 + y * 31) % 7) - 3;
        final idleX = math.sin(wave + x * .55 + y * .28) * 7.5 + math.sin(wave * 1.7 + y * .4) * 2.4;
        final idleY = math.cos(wave + y * .48 + x * .22) * 7.5 + math.cos(wave * 1.4 + x * .35) * 2.4;
        final dx = idleX * (1 - progress) + progress * jitter * spread;
        final dy = idleY * (1 - progress) + progress * (((x * 13 + y * 7) % 7) - 3) * spread;
        final dest = Rect.fromLTWH(x * cellW + dx, y * cellH + dy, cellW + 0.8, cellH + 0.8);
        canvas.drawImageRect(image, Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1), dest, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ParticlePainter old) =>
      old.image != image || old.progress != progress || old.drift != drift || old.dark != dark;
}
