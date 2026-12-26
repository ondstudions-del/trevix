import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/xmas.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_text.dart';
import '../../widgets/logo.dart';

// ───────────── paleta navideña (solo en REGALOS DE NAVIDAD) ─────────────

const xmasGold = Color(0xFFF5C542);
const xmasGoldDeep = Color(0xFFC9A227);
const xmasRed = Color(0xFFE23744);
const xmasRedDeep = Color(0xFFA3142C);
const xmasGreen = Color(0xFF1E8C55);
const xmasPine = Color(0xFF14532D);
const xmasPineDeep = Color(0xFF0B3D2C);
const xmasNight = Color(0xFF070B1A);

const xmasRedGradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [xmasRed, xmasRedDeep]);
const xmasPineGradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1B6B42), xmasPine, xmasPineDeep]);
const xmasNightGradient = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0D1A3A), xmasNight]);

/// Botón principal de la temporada: rojo navideño con filo dorado (equivale a GradientButton dentro de Navidad).
class XmasButton extends StatelessWidget {
  const XmasButton({super.key, required this.label, this.onPressed, this.icon, this.loading = false, this.height = 52, this.expand = true});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final double height;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final radius = BorderRadius.circular(height / 2.6);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled || loading ? 1 : .5,
      child: Container(
        width: expand ? double.infinity : null,
        height: height,
        decoration: BoxDecoration(
          gradient: xmasRedGradient,
          borderRadius: radius,
          border: Border.all(color: Tx.alpha(xmasGold, .55)),
          boxShadow: enabled ? [BoxShadow(color: Tx.alpha(xmasRed, .38), blurRadius: 22, offset: const Offset(0, 8))] : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: enabled ? onPressed : null,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: expand ? 18 : 16),
              child: Center(
                widthFactor: 1,
                child: loading
                    ? const CupertinoActivityIndicator(color: Colors.white)
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        if (icon != null) ...[Icon(icon, size: height < 44 ? 16 : 19, color: Colors.white), const SizedBox(width: 8)],
                        Flexible(
                          child: Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Tx.body(height < 44 ? 13 : 15.5, weight: FontWeight.w700, color: Colors.white)),
                        ),
                      ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Copos de nieve suaves y fijos sobre los fondos festivos.
class XmasSnow extends StatelessWidget {
  const XmasSnow({super.key, this.density = 1, this.opacity = .55});

  final double density;
  final double opacity;

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _SnowPainter(density, opacity), size: Size.infinite, isComplex: true)));
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.density, this.opacity);

  final double density;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(7);
    final n = (size.width * size.height / 900 * density).clamp(10, 260).round();
    final p = Paint()..color = Colors.white;
    for (var i = 0; i < n; i++) {
      final s = .6 + r.nextDouble() * 1.6;
      p.color = Colors.white.withValues(alpha: opacity * (.25 + r.nextDouble() * .75));
      canvas.drawCircle(Offset(r.nextDouble() * size.width, r.nextDouble() * size.height), s, p);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter old) => old.density != density || old.opacity != opacity;
}

/// Árbol de Navidad dibujado (sustituye al emoji): tres niveles, estrella dorada y bolas.
class XmasTreeMark extends StatelessWidget {
  const XmasTreeMark({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: SizedBox(width: size * .82, height: size, child: CustomPaint(painter: const _TreePainter(), isComplex: true)));
}

class _TreePainter extends CustomPainter {
  const _TreePainter();

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final trunk = Paint()..color = const Color(0xFF7C4A21);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * .43, h * .84, w * .14, h * .14), Radius.circular(w * .03)), trunk);
    final leaf = Paint()
      ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF34C77B), Color(0xFF15803D)])
          .createShader(Offset.zero & s);
    for (var i = 0; i < 3; i++) {
      final top = h * (.12 + i * .2);
      final bottom = h * (.42 + i * .22);
      final half = w * (.26 + i * .12);
      final path = Path()
        ..moveTo(w / 2, top)
        ..quadraticBezierTo(w / 2 + half * .35, top + (bottom - top) * .45, w / 2 + half, bottom)
        ..quadraticBezierTo(w / 2, bottom + h * .035, w / 2 - half, bottom)
        ..quadraticBezierTo(w / 2 - half * .35, top + (bottom - top) * .45, w / 2, top)
        ..close();
      canvas.drawPath(path, leaf);
    }
    const balls = [(.38, .40, xmasRed), (.62, .55, xmasGold), (.33, .70, Color(0xFF60A5FA)), (.66, .78, xmasRed), (.5, .63, Colors.white)];
    for (final (x, y, c) in balls) {
      canvas.drawCircle(Offset(w * x, h * y), w * .045, Paint()..color = c);
    }
    final star = Path();
    final cx = w / 2, cy = h * .1, ro = w * .13, ri = w * .055;
    for (var k = 0; k < 10; k++) {
      final a = -math.pi / 2 + k * math.pi / 5;
      final r = k.isEven ? ro : ri;
      final pt = Offset(cx + math.cos(a) * r, cy + math.sin(a) * r);
      k == 0 ? star.moveTo(pt.dx, pt.dy) : star.lineTo(pt.dx, pt.dy);
    }
    star.close();
    canvas.drawPath(star, Paint()..color = xmasGold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Insignia cuadrada (verde pino + árbol) para filas y encabezados.
class XmasBadge extends StatelessWidget {
  const XmasBadge({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: xmasPineGradient,
        borderRadius: BorderRadius.circular(size * .3),
        border: Border.all(color: Tx.alpha(xmasGold, .5)),
        boxShadow: [BoxShadow(color: Tx.alpha(xmasGreen, .35), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      alignment: Alignment.center,
      child: XmasTreeMark(size: size * .66),
    );
  }
}

/// Tarjeta de la publicación de REGALOS DE NAVIDAD (feed y vista previa al crear).
class XmasPostBanner extends StatelessWidget {
  const XmasPostBanner({super.key, required this.giftsCount, required this.cta, this.ctaIcon, this.onTap});

  final int giftsCount;
  final String cta;
  final IconData? ctaIcon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(18);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: r,
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: r,
            gradient: xmasPineGradient,
            border: Border.all(color: Tx.alpha(xmasGold, .55)),
          ),
          child: ClipRRect(
            borderRadius: r,
            child: Stack(children: [
              const Positioned.fill(child: XmasSnow(density: .7, opacity: .5)),
              Positioned(
                right: -18,
                top: -18,
                child: Container(
                  width: 70,
                  height: 70,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Tx.alpha(xmasGold, .35), Tx.alpha(xmasGold, 0)])),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Row(children: [
                  const XmasTreeMark(size: 46),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('REGALOS DE NAVIDAD', maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.display(14, weight: FontWeight.w800, color: xmasGold).copyWith(letterSpacing: .6)),
                      const SizedBox(height: 3),
                      Row(children: [
                        const Icon(CupertinoIcons.gift_fill, size: 13, color: Colors.white),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            giftsCount == 1 ? tr('1 regalo bajo el árbol') : tr('{n} regalos bajo el árbol', {'n': grouped(giftsCount)}),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Tx.body(12.5, weight: FontWeight.w600, color: Colors.white.withValues(alpha: .88)),
                          ),
                        ),
                      ]),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: xmasRedGradient,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Tx.alpha(xmasGold, .7)),
                      boxShadow: [BoxShadow(color: Tx.alpha(xmasRedDeep, .5), blurRadius: 12, offset: const Offset(0, 4))],
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (ctaIcon != null) ...[Icon(ctaIcon, size: 14, color: Colors.white), const SizedBox(width: 5)],
                      Text(cta, style: Tx.body(12.5, weight: FontWeight.w800, color: Colors.white)),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Vidrio oscuro sobre la escena 3D.
class XmasGlass extends StatelessWidget {
  const XmasGlass({super.key, required this.child, this.padding = const EdgeInsets.all(10), this.radius = 99});

  final Widget child;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: const Color(0xB30F0F12),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: TxDark.borderStrong),
          ),
          child: child,
        ),
      ),
    );
  }
}

class XmasGlassIcon extends StatelessWidget {
  const XmasGlassIcon({super.key, required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: XmasGlass(padding: const EdgeInsets.all(10), child: Icon(icon, size: 18, color: Colors.white)),
    );
  }
}

class XmasStat extends StatelessWidget {
  const XmasStat({super.key, required this.icon, required this.value, required this.label, this.color = xmasGold});

  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        decoration: BoxDecoration(color: TxDark.surface3, borderRadius: BorderRadius.circular(Tx.radiusMd), border: Border.all(color: TxDark.border)),
        child: Column(children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(height: 3),
          FittedBox(child: Text(value, style: TxDark.display(16, weight: FontWeight.w800))),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TxDark.body(11, color: TxDark.muted)),
        ]),
      ),
    );
  }
}

/// Cuenta regresiva hasta la apertura de los regalos (con la hora del servidor).
class XmasCountdown extends StatefulWidget {
  const XmasCountdown({super.key, required this.season, this.compact = false});

  final XmasSeason season;
  final bool compact;

  @override
  State<XmasCountdown> createState() => _XmasCountdownState();
}

class _XmasCountdownState extends State<XmasCountdown> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.season.remaining;
    final d = left.inDays;
    String two(int n) => n.toString().padLeft(2, '0');
    Widget cell(String v, String l) => Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(color: Tx.alpha(Colors.black, .25), borderRadius: BorderRadius.circular(12), border: Border.all(color: Tx.alpha(xmasGold, .25))),
            child: Column(children: [
              Text(v, style: TxDark.display(widget.compact ? 18 : 21, weight: FontWeight.w800, color: xmasGold)),
              Text(l, style: TxDark.body(10.5, color: TxDark.muted)),
            ]),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(tr('Los regalos se abren en'), style: TxDark.body(11.5, weight: FontWeight.w600, color: TxDark.muted)),
      const SizedBox(height: 6),
      Row(children: [
        cell('$d', d == 1 ? tr('día') : tr('días')),
        cell(two(left.inHours % 24), tr('horas')),
        cell(two(left.inMinutes % 60), tr('min')),
        cell(two(left.inSeconds % 60), tr('seg')),
      ]),
    ]);
  }
}

/// Fondo navideño cuando el teléfono no puede mostrar la escena 3D.
class XmasFallbackBackdrop extends StatelessWidget {
  const XmasFallbackBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(gradient: xmasNightGradient),
      child: Stack(fit: StackFit.expand, children: [
        XmasSnow(density: .6),
        Align(alignment: Alignment(0, -.3), child: XmasTreeMark(size: 190)),
      ]),
    );
  }
}

/// Muestra de un regalo en 2D (papel, cinta y moño) para listas y selectores.
class XmasGiftSwatch extends StatelessWidget {
  const XmasGiftSwatch({super.key, required this.color, this.hex, this.size = 40, this.opened = false, this.ribbon = true});

  final String color;
  final String? hex;
  final double size;
  final bool opened;
  final bool ribbon;

  static Color parse(String? hex) {
    final h = (hex ?? '').replaceAll('#', '');
    return Color(int.tryParse(h.length == 6 ? 'FF$h' : 'FFD62828', radix: 16) ?? 0xFFD62828);
  }

  static Gradient? special(String color) => switch (color) {
        'arcoiris' => const LinearGradient(
            colors: [Color(0xFFEF4444), Color(0xFFF59E0B), Color(0xFF10B981), Color(0xFF2563EB), Color(0xFF7C3AED)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        'aurora' => const LinearGradient(colors: [Color(0xFF22D3EE), Color(0xFF8B5CF6), Color(0xFF10B981)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        _ => null,
      };

  static Color ribbonFor(String color) => switch (color) {
        'dorado' || 'arcoiris' => Colors.white,
        'blanco' || 'plateado' => xmasRed,
        'rojo' || 'verde' || 'negro' => xmasGold,
        _ => const Color(0xFFFAFAFA),
      };

  @override
  Widget build(BuildContext context) {
    final g = special(color);
    final rc = ribbonFor(color);
    return Opacity(
      opacity: opened ? .7 : 1,
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .26),
          color: g == null ? parse(hex) : null,
          gradient: g,
          border: Border.all(color: Tx.alpha(Colors.white, .14)),
        ),
        child: ribbon
            ? Stack(alignment: Alignment.center, children: [
                Container(width: size * .16, color: rc),
                Container(height: size * .16, color: rc),
                Container(
                  width: size * .3,
                  height: size * .3,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: rc, border: Border.all(color: Tx.alpha(Colors.black, .15))),
                ),
              ])
            : null,
      ),
    );
  }
}

String xmasOptionLabel(List<XmasOption> list, String key) {
  for (final o in list) {
    if (o.key == key) return o.label;
  }
  if (key.isEmpty) return '';
  return key[0].toUpperCase() + key.substring(1);
}

String xmasDesign(XmasGift g, XmasSeason s) => [
      xmasOptionLabel(s.colors, g.color),
      xmasOptionLabel(s.sizes, g.size),
      xmasOptionLabel(s.textures, g.texture),
      '${tr('moño')} ${xmasOptionLabel(s.bows, g.bow).toLowerCase()}',
    ].join(' · ');

Widget _moneyRow(String label, String value, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(label, style: TxDark.body(13, color: TxDark.muted))),
        Text(value, style: TxDark.body(strong ? 15 : 13.5, weight: strong ? FontWeight.w800 : FontWeight.w600, color: strong ? xmasGold : TxDark.text)),
      ]),
    );

/// Detalle de un regalo ya visible para quien mira (lo que envié o lo que abrí).
Future<void> showXmasGiftDetail(BuildContext context, XmasGift g, XmasSeason s, {bool recipientView = false}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => TxDark.scope(
      context,
      _GiftPanel(gift: g, season: s, recipientView: recipientView, title: recipientView ? tr('Regalo abierto') : tr('Tu regalo')),
    ),
  );
}

/// «¡Abriste un regalo!»: quién lo envió, el diseño, la nota y el valor acreditado.
Future<void> showXmasReveal(BuildContext context, XmasGift g, XmasSeason s, {String message = ''}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Cerrar'),
    barrierColor: const Color(0xAA000000),
    transitionDuration: const Duration(milliseconds: 260),
    transitionBuilder: (_, a, __, child) => ScaleTransition(
      scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: a, child: child),
    ),
    pageBuilder: (ctx, _, __) => TxDark.scope(
      context,
      SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Material(
              color: Colors.transparent,
              child: _GiftPanel(gift: g, season: s, recipientView: true, title: tr('¡Abriste un regalo!'), message: message, dialog: true),
            ),
          ),
        ),
      ),
    ),
  );
}

class _GiftPanel extends StatelessWidget {
  const _GiftPanel({required this.gift, required this.season, required this.recipientView, required this.title, this.message = '', this.dialog = false});

  final XmasGift gift;
  final XmasSeason season;
  final bool recipientView;
  final String title;
  final String message;
  final bool dialog;

  @override
  Widget build(BuildContext context) {
    final g = gift;
    final sender = g.sender;
    final body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(child: XmasGiftSwatch(color: g.color, hex: g.raw['hex'] is String ? g.raw['hex'] as String : null, size: 64)),
      const SizedBox(height: 12),
      GradientText(title,
          align: TextAlign.center,
          gradient: const LinearGradient(colors: [xmasGold, Color(0xFFFFE8A3), xmasGold]),
          style: TxDark.display(22, weight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(xmasDesign(g, season), textAlign: TextAlign.center, style: TxDark.body(12.5, color: TxDark.muted)),
      if (recipientView && sender != null) ...[
        const SizedBox(height: 14),
        GestureDetector(
          onTap: () => openProfile(context, sender.username),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Avatar(user: sender, size: 36),
            const SizedBox(width: 10),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('De'), style: TxDark.body(11, color: TxDark.subtle)),
                EmojiText(sender.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TxDark.body(15, weight: FontWeight.w700)),
              ]),
            ),
          ]),
        ),
      ],
      if (!recipientView && g.recipient != null) ...[
        const SizedBox(height: 10),
        Text(tr('Para {name}', {'name': g.recipient!.displayName}), textAlign: TextAlign.center, style: TxDark.body(13.5, weight: FontWeight.w600)),
      ],
      if ((g.note ?? '').isNotEmpty) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: TxDark.surface3, borderRadius: BorderRadius.circular(Tx.radiusMd), border: Border.all(color: Tx.alpha(xmasGold, .25))),
          child: Text('“${g.note}”', textAlign: TextAlign.center, style: TxDark.body(14, height: 1.4)),
        ),
      ],
      const SizedBox(height: 14),
      if (g.price != null) _moneyRow(tr('Valor del regalo'), g.price!.formatted),
      if (g.commission != null) _moneyRow(tr('Comisión de TREVIX ({pct} %)', {'pct': g.commissionPct}), '− ${g.commission!.formatted}'),
      if (g.net != null)
        _moneyRow(
          recipientView ? tr('Acreditado a tu monedero') : (g.isOpened ? tr('Recibió') : tr('Recibirá al abrirlo')),
          g.net!.formatted,
          strong: true,
        ),
      if (g.isDemo) Text(tr('Regalo de demostración: no mueve dinero real.'), textAlign: TextAlign.center, style: TxDark.body(11.5, color: TxDark.subtle)),
      if (!recipientView && g.isPending)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(tr('Es secreto hasta que termine la temporada.'), textAlign: TextAlign.center, style: TxDark.body(12, color: TxDark.subtle)),
        ),
      if (g.createdAt != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(fullDate(g.createdAt), textAlign: TextAlign.center, style: TxDark.body(11.5, color: TxDark.subtle)),
        ),
      if (message.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(message, textAlign: TextAlign.center, style: TxDark.body(13, weight: FontWeight.w700, color: Tx.success)),
      ],
      const SizedBox(height: 16),
      XmasButton(label: dialog ? tr('Gracias') : tr('Listo'), height: 46, onPressed: () => Navigator.of(context).pop()),
    ]);
    return Container(
      padding: EdgeInsets.fromLTRB(18, 18, 18, dialog ? 18 : 18 + MediaQuery.of(context).viewPadding.bottom),
      decoration: BoxDecoration(
        color: TxDark.surface2,
        borderRadius: dialog ? BorderRadius.circular(Tx.radiusXl) : const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: Tx.alpha(xmasGold, .35)),
      ),
      child: SingleChildScrollView(child: body),
    );
  }
}
