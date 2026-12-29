import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/chat_wallpaper_scenes.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/logo.dart';

/// Mini pantalla de TREVIX que muestra el Liquid Glass o el diseño original.
class UniverseGlassDemo extends StatelessWidget {
  const UniverseGlassDemo({super.key, required this.glass, required this.time, required this.still});

  final bool glass;
  final ValueListenable<double> time;
  final bool still;

  static const _w = 220.0, _h = 300.0;

  Widget _surface(Widget child, double radius, {EdgeInsetsGeometry? padding}) {
    final r = BorderRadius.circular(radius);
    return AnimatedSwitcher(
      duration: Duration(milliseconds: still ? 0 : 240),
      child: glass
          ? LiquidGlassPane(
              key: const ValueKey(true),
              dark: true,
              borderRadius: r,
              fill: Tx.alpha(TxDark.surface1, .22),
              padding: padding,
              child: child,
            )
          : Container(
              key: const ValueKey(false),
              padding: padding,
              decoration: BoxDecoration(color: TxDark.surface2, borderRadius: r, border: Border.all(color: TxDark.borderStrong)),
              child: child,
            ),
    );
  }

  Widget _bar(double w, [double a = .7]) => Container(
        width: w,
        height: 5,
        decoration: BoxDecoration(color: Tx.alpha(Colors.white, a), borderRadius: BorderRadius.circular(3)),
      );

  Widget _post(List<Color> colors) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        height: 92,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        ),
        alignment: Alignment.bottomLeft,
        padding: const EdgeInsets.all(10),
        child: Row(children: [
          const Icon(CupertinoIcons.heart_fill, size: 12, color: Colors.white),
          const SizedBox(width: 5),
          _bar(34),
          const Spacer(),
          const Icon(CupertinoIcons.chat_bubble_fill, size: 11, color: Colors.white),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final b = Tx.brandColors;
    final feed = Column(children: [
      _post([b.core, b.secondary]),
      _post([Tx.pink, b.mid]),
      _post([b.secondary, b.tertiary]),
      _post([b.strong, Tx.pink]),
    ]);
    const tabs = [CupertinoIcons.house_fill, CupertinoIcons.search, CupertinoIcons.plus_circle_fill, CupertinoIcons.person_fill];

    final screen = SizedBox(
      width: _w,
      height: _h,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: BackdropGroup(
          child: Stack(fit: StackFit.expand, children: [
            WallpaperScene.all['mesh_iris']!.paint(compact: true),
            Positioned(
              left: 14,
              right: 14,
              top: 0,
              height: _h,
              child: ValueListenableBuilder<double>(
                valueListenable: time,
                child: feed,
                builder: (_, t, c) => OverflowBox(
                  alignment: Alignment.topCenter,
                  maxHeight: 420,
                  child: Transform.translate(offset: Offset(0, 20 - (still ? 30 : 50 + 50 * math.sin(t * .7))), child: c),
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              top: 12,
              child: Row(children: [
                _surface(
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    const TrevixLogo(size: 16),
                    const SizedBox(width: 6),
                    Text('TREVIX', style: TxDark.display(11).copyWith(letterSpacing: 1)),
                  ]),
                  14,
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                ),
                const Spacer(),
                _surface(const SizedBox(width: 28, height: 28, child: Icon(CupertinoIcons.bell_fill, size: 13, color: Colors.white)), 14),
                const SizedBox(width: 6),
                _surface(const SizedBox(width: 28, height: 28, child: Icon(CupertinoIcons.paperplane_fill, size: 13, color: Colors.white)), 14),
              ]),
            ),
            Positioned(
              left: 22,
              right: 22,
              top: 128,
              child: ValueListenableBuilder<double>(
                valueListenable: time,
                builder: (_, t, c) => Transform.translate(offset: Offset(still ? 0 : math.sin(t * 1.1) * 8, 0), child: c),
                child: _surface(
                  Row(children: [
                    Container(width: 26, height: 26, decoration: BoxDecoration(shape: BoxShape.circle, gradient: Tx.brand)),
                    const SizedBox(width: 9),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_bar(70), const SizedBox(height: 6), _bar(46, .4)])),
                    const Icon(CupertinoIcons.sparkles, size: 15, color: Colors.white),
                  ]),
                  16,
                  padding: const EdgeInsets.all(10),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: _surface(
                SizedBox(
                  height: 42,
                  child: ValueListenableBuilder<double>(
                    valueListenable: time,
                    builder: (_, t, __) {
                      final pos = still ? 0.0 : (1.5 + 1.5 * math.sin(t * .8));
                      return LayoutBuilder(builder: (_, box) {
                        final cell = box.maxWidth / tabs.length;
                        return Stack(children: [
                          Positioned(
                            left: cell * pos + 4,
                            top: 4,
                            bottom: 4,
                            width: cell - 8,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: glass ? Tx.alpha(Colors.white, .18) : Tx.alpha(b.core, .35),
                                borderRadius: BorderRadius.circular(17),
                              ),
                            ),
                          ),
                          Row(children: [
                            for (final i in tabs) Expanded(child: Center(child: Icon(i, size: 17, color: Colors.white))),
                          ]),
                        ]);
                      });
                    },
                  ),
                ),
                21,
              ),
            ),
          ]),
        ),
      ),
    );

    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: FittedBox(
          fit: BoxFit.contain,
          child: ValueListenableBuilder<double>(
            valueListenable: time,
            builder: (_, t, c) {
              final a = still ? 0.0 : math.sin(t * .8);
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, .0012)
                  ..rotateY(a * .14)
                  ..rotateX(still ? 0 : math.cos(t * .6) * .04),
                child: c,
              );
            },
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: TxDark.surface1,
                borderRadius: BorderRadius.circular(35),
                border: Border.all(color: Tx.alpha(Colors.white, .22)),
                boxShadow: [BoxShadow(color: Tx.alpha(b.core, .45), blurRadius: 40, offset: const Offset(0, 14))],
              ),
              child: screen,
            ),
          ),
        ),
      ),
    );
  }
}
