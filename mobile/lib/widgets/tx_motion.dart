import 'package:flutter/widgets.dart';

import '../core/appearance.dart';

/// Animaciones comunes de TREVIX. Todas respetan «Reducir movimiento».
class TxMotion {
  TxMotion._();

  static const fast = Duration(milliseconds: 180);
  static const normal = Duration(milliseconds: 240);
  static const curve = Curves.easeOutCubic;

  static Duration of(BuildContext context, [Duration d = normal]) => Appearance.motionReduced(context) ? Duration.zero : d;

  static final Set<Object> _seen = {};

  /// true la primera vez que aparece [key] en la sesión.
  static bool first(Object key) {
    if (_seen.length > 2000) _seen.clear();
    return _seen.add(key);
  }
}

/// Entrada suave: fundido y un pequeño desplazamiento hacia arriba.
class TxEntrance extends StatefulWidget {
  const TxEntrance({super.key, required this.child, this.index = 0, this.id, this.offset = 14, this.stagger = 35, this.enabled = true, this.skipWhileScrolling = false});

  final Widget child;
  final bool enabled;

  /// No anima si la lista que lo contiene se está desplazando.
  final bool skipWhileScrolling;

  /// Posición para escalonar la aparición.
  final int index;

  /// Si se indica, la entrada solo se reproduce la primera vez que aparece ese elemento.
  final Object? id;
  final double offset;
  final int stagger;

  @override
  State<TxEntrance> createState() => _TxEntranceState();
}

class _TxEntranceState extends State<TxEntrance> with SingleTickerProviderStateMixin {
  AnimationController? _c;
  late Animation<double> _t;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final id = widget.id;
    final fresh = id == null || TxMotion.first(id);
    if (!fresh || !widget.enabled || Appearance.motionReduced(context)) return;
    if (widget.skipWhileScrolling) {
      final pos = context.findAncestorStateOfType<ScrollableState>()?.position;
      if (pos != null && (pos.isScrollingNotifier.value || (pos.hasPixels && pos.pixels > 8))) return;
    }
    final delay = widget.index.clamp(0, 8) * widget.stagger;
    const run = 260;
    final c = AnimationController(vsync: this, duration: Duration(milliseconds: delay + run));
    _c = c;
    _t = CurvedAnimation(parent: c, curve: Interval(delay / (delay + run), 1, curve: TxMotion.curve));
    c.forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return widget.child;
    return FadeTransition(
      opacity: _t,
      child: AnimatedBuilder(
        animation: _t,
        child: widget.child,
        builder: (_, child) => Transform.translate(offset: Offset(0, (1 - _t.value) * widget.offset), child: child),
      ),
    );
  }
}

/// Contador que cambia deslizándose.
class TxCounter extends StatelessWidget {
  const TxCounter(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final child = Text(text, key: ValueKey(text), maxLines: 1, style: style);
    if (Appearance.motionReduced(context)) return child;
    return AnimatedSwitcher(
      duration: TxMotion.fast,
      switchInCurve: TxMotion.curve,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(position: Tween(begin: const Offset(0, .45), end: Offset.zero).animate(anim), child: child),
      ),
      child: child,
    );
  }
}

/// Cambio suave entre carga, contenido y vacío.
class TxSwitcher extends StatelessWidget {
  const TxSwitcher({super.key, required this.state, required this.child});

  final Object state;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final keyed = KeyedSubtree(key: ValueKey(state), child: child);
    if (Appearance.motionReduced(context)) return keyed;
    return AnimatedSwitcher(
      duration: TxMotion.normal,
      switchInCurve: TxMotion.curve,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, fit: StackFit.passthrough, children: [
        for (final p in previous) IgnorePointer(child: p),
        if (current != null) current,
      ]),
      child: keyed,
    );
  }
}

/// Fundido de un sliver cuando cambia de estado (carga, contenido o vacío).
class TxSliverFade extends StatefulWidget {
  const TxSliverFade({super.key, required this.state, required this.sliver});

  final Object state;
  final Widget sliver;

  @override
  State<TxSliverFade> createState() => _TxSliverFadeState();
}

class _TxSliverFadeState extends State<TxSliverFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: TxMotion.normal, value: 1);
  late final Animation<double> _fade = CurvedAnimation(parent: _c, curve: TxMotion.curve);

  @override
  void didUpdateWidget(covariant TxSliverFade old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state && !Appearance.motionReduced(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SliverFadeTransition(opacity: _fade, sliver: widget.sliver);
}

/// Pestañas que conservan su estado y cambian con un fundido.
class TxTabStack extends StatefulWidget {
  const TxTabStack({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<TxTabStack> createState() => _TxTabStackState();
}

class _TxTabStackState extends State<TxTabStack> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: TxMotion.fast, value: 1);
  late final Animation<double> _fade = Tween(begin: .35, end: 1.0).animate(CurvedAnimation(parent: _c, curve: TxMotion.curve));

  @override
  void didUpdateWidget(covariant TxTabStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !Appearance.motionReduced(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _fade,
        child: IndexedStack(index: widget.index, children: widget.children),
      );
}
