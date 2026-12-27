import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import 'logo.dart';

const double _trigger = 96;

/// «Tirar para actualizar» con la marca para listas con slivers: el «#» del logo se dibuja al tirar y se anima mientras carga.
class TxSliverRefresh extends StatelessWidget {
  const TxSliverRefresh({super.key, required this.onRefresh, this.topOffset = 0});

  final Future<void> Function() onRefresh;

  /// Baja el indicador para que quede visible debajo de una barra superpuesta.
  final double topOffset;

  @override
  Widget build(BuildContext context) {
    return CupertinoSliverRefreshControl(
      refreshTriggerPullDistance: _trigger,
      refreshIndicatorExtent: 64,
      onRefresh: () async {
        HapticFeedback.mediumImpact();
        await onRefresh();
      },
      builder: (context, mode, pulled, trigger, extent) {
        if (mode == RefreshIndicatorMode.inactive) return const SizedBox.shrink();
        final progress = (pulled / trigger).clamp(0.0, 1.0);
        final indicator = Center(
          child: _ArmHaptic(
            armed: mode != RefreshIndicatorMode.drag,
            child: TxRefreshMark(
              progress: progress,
              busy: mode == RefreshIndicatorMode.armed || mode == RefreshIndicatorMode.refresh,
              done: mode == RefreshIndicatorMode.done,
            ),
          ),
        );
        if (topOffset <= 0) return indicator;
        return Transform.translate(offset: Offset(0, topOffset), child: indicator);
      },
    );
  }
}

/// Lo mismo para cualquier lista (reemplaza al RefreshIndicator de Material): el indicador flota arriba mientras carga.
class TxRefresh extends StatefulWidget {
  const TxRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.edgeOffset = 0,
    this.color,
    this.backgroundColor,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final double edgeOffset;

  /// Se aceptan por compatibilidad con RefreshIndicator; el indicador siempre usa la marca.
  final Color? color;
  final Color? backgroundColor;

  @override
  State<TxRefresh> createState() => _TxRefreshState();
}

class _TxRefreshState extends State<TxRefresh> {
  double _pull = 0;
  bool _armed = false;
  bool _busy = false;
  bool _closing = false;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical || _busy) return false;
    if (n is ScrollUpdateNotification) {
      final over = math.max(0.0, n.metrics.minScrollExtent - n.metrics.pixels);
      if (n.dragDetails != null) {
        final armed = over >= _trigger;
        if (armed && !_armed) HapticFeedback.selectionClick();
        setState(() {
          _pull = over;
          _armed = armed;
          _closing = false;
        });
      } else if (_armed) {
        _start();
      } else if (_pull != over) {
        setState(() => _pull = over);
      }
    } else if (n is OverscrollNotification && n.dragDetails != null && n.overscroll < 0) {
      setState(() {
        _pull = math.min(_pull - n.overscroll, _trigger * 1.6);
        _armed = _pull >= _trigger;
      });
    } else if (n is ScrollEndNotification) {
      if (_armed) {
        _start();
      } else if (_pull != 0) {
        setState(() => _pull = 0);
      }
    }
    return false;
  }

  Future<void> _start() async {
    if (_busy) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _busy = true;
      _armed = false;
    });
    try {
      await widget.onRefresh();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _busy = false;
      _closing = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (mounted) {
      setState(() {
        _closing = false;
        _pull = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_pull / _trigger).clamp(0.0, 1.0);
    final visible = _busy || _closing || progress > .05;
    final drop = _busy || _closing ? 18.0 : math.min(_pull * .45, 40.0);
    return Stack(children: [
      NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics())),
          child: widget.child,
        ),
      ),
      Positioned(
        top: widget.edgeOffset + drop - 8,
        left: 0,
        right: 0,
        child: IgnorePointer(
          child: Center(
            child: AnimatedOpacity(
              opacity: visible && !_closing ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: Tx.surface2,
                  shape: BoxShape.circle,
                  border: Border.all(color: Tx.border),
                  boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .22), blurRadius: 16, offset: const Offset(0, 6))],
                ),
                child: TxRefreshMark(progress: _busy || _closing ? 1 : progress, busy: _busy, done: _closing),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Vibración suave al pasar el umbral en el control de slivers.
class _ArmHaptic extends StatefulWidget {
  const _ArmHaptic({required this.armed, required this.child});

  final bool armed;
  final Widget child;

  @override
  State<_ArmHaptic> createState() => _ArmHapticState();
}

class _ArmHapticState extends State<_ArmHaptic> {
  @override
  void didUpdateWidget(covariant _ArmHaptic old) {
    super.didUpdateWidget(old);
    if (widget.armed && !old.armed) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Logo dentro de un anillo con el degradado: el «#» se dibuja con [progress] y, mientras [busy], se redibuja en bucle
/// con el anillo girando.
class TxRefreshMark extends StatefulWidget {
  const TxRefreshMark({super.key, required this.progress, this.busy = false, this.done = false, this.size = 40});

  final double progress;
  final bool busy;
  final bool done;
  final double size;

  @override
  State<TxRefreshMark> createState() => _TxRefreshMarkState();
}

class _TxRefreshMarkState extends State<TxRefreshMark> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant TxRefreshMark old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.busy && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!widget.busy && _spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.progress;
    final busy = widget.busy;
    final done = widget.done;
    final scale = done ? 1.0 : .6 + .4 * Curves.easeOutBack.transform(p);
    return Opacity(
      opacity: done ? 1 : Curves.easeOut.transform(p),
      child: Transform.scale(
        scale: scale,
        child: SizedBox.square(
          dimension: widget.size,
          child: AnimatedBuilder(
            animation: _spin,
            builder: (context, _) {
              final t = _spin.value;
              // En carga: el «#» se dibuja (0–.6), respira (.6–.85) y se borra rápido (.85–1).
              final draw = !busy
                  ? (done ? 1.0 : p)
                  : t < .6
                      ? Curves.easeInOutCubic.transform(t / .6)
                      : t < .85
                          ? 1.0
                          : 1 - (t - .85) / .15;
              final pulse = busy && t >= .6 && t < .85 ? 1 + .06 * math.sin((t - .6) / .25 * math.pi) : 1.0;
              return CustomPaint(
                painter: _RingPainter(
                  progress: busy ? .3 + .4 * (1 + math.sin(t * 2 * math.pi)) / 2 : (done ? 1 : p),
                  rotation: busy ? t * 4 * math.pi : p * math.pi,
                  track: Tx.surface3,
                  gradient: Tx.ring,
                ),
                child: Center(
                  child: Transform.scale(
                    scale: pulse,
                    child: TrevixLogo(size: widget.size * .6, progress: draw),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.rotation, required this.track, required this.gradient});

  final double progress;
  final double rotation;
  final Color track;
  final Gradient gradient;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 3.0;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    canvas.drawArc(arc, 0, 2 * math.pi, false, Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke);
    if (progress <= 0) return;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(rotation - math.pi / 2);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawArc(arc, 0, 2 * math.pi * progress, false, Paint()
      ..shader = gradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.rotation != rotation || old.track != track;
}
