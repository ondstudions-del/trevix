import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/pet_assets.dart';
import '../../core/pet_model_cache.dart';
import '../../core/pet_model_viewer.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../models/pet_streak.dart';
import '../../widgets/common.dart';
import '../../widgets/logo.dart';
import '../pet_game/pet_dragon_game_screen.dart';

import '../../widgets/emoji_text.dart';
/// Chip de racha: 🔥 solo (huevo incubando) o 🔥×N tras eclosionar (≥3 días / baby).
class PetStreakChip extends StatelessWidget {
  const PetStreakChip({
    super.key,
    required this.days,
    this.compact = false,
    this.lit = true,
    this.showDays = true,
    this.onTap,
  });

  final int days;
  final bool compact;

  /// false = racha apagada tras medianoche (aún no escribieron hoy).
  final bool lit;

  /// false = solo 🔥 (periodo de eclosión del huevo).
  final bool showDays;
  final VoidCallback? onTap;

  /// Eclosión a los 3 días de racha (stage baby).
  static bool isHatched({String? stage, int days = 0}) =>
      stage == 'baby' || days >= 3;

  @override
  Widget build(BuildContext context) {
    final count = showDays && days >= 1;
    final n = days < 1 ? 1 : days;
    final accent = lit ? Tx.purple500 : Tx.subtle;
    final child = Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? (count ? 5 : 4) : (count ? 7 : 5), vertical: compact ? 2 : 3),
      decoration: BoxDecoration(
        gradient: lit
            ? LinearGradient(colors: [Tx.alpha(Tx.purple, .28), Tx.alpha(Tx.purple500, .18)])
            : null,
        color: lit ? null : Tx.alpha(Tx.surface4, .9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: lit ? Tx.alpha(Tx.purple500, .45) : Tx.border),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Opacity(
          opacity: lit ? 1 : 0.55,
          child: TxEmojiText('🔥', style: TextStyle(fontSize: compact ? 12 : 13, height: 1)),
        ),
        if (count) ...[
          const SizedBox(width: 2),
          Text(
            '×$n',
            style: Tx.body(compact ? 11 : 12, weight: FontWeight.w800, color: accent),
          ),
        ],
      ]),
    );
    if (onTap == null) return child;
    return GestureDetector(onTap: onTap, child: child);
  }
}

/// Poster instantáneo mientras carga el GLB (evita el «parpadeo» al reentrar al chat).
class PetStagePoster extends StatelessWidget {
  const PetStagePoster({super.key, required this.stage});

  final String stage;

  @override
  Widget build(BuildContext context) {
    final baby = stage == 'baby';
    return ClipRRect(
      borderRadius: BorderRadius.circular(Tx.radiusLg),
      child: CustomPaint(
        painter: _PetSceneBackdrop(baby: baby),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Escena de fondo del huevo (noche cálida con nido) o del dragón (amanecer). Sin emojis.
class _PetSceneBackdrop extends CustomPainter {
  _PetSceneBackdrop({required this.baby});

  final bool baby;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final top = baby ? const Color(0xFF0E7490) : const Color(0xFF1E1B4B);
    final mid = baby ? const Color(0xFF7C3AED) : const Color(0xFF4C1D95);
    final low = baby ? const Color(0xFFF59E0B) : const Color(0xFFBE185D);
    canvas.drawRect(
      rect,
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, mid, low]).createShader(rect),
    );
    // Estrellas (posiciones fijas para que no parpadee al reconstruir).
    final star = Paint()..color = const Color(0xFFFFFFFF);
    const stars = [
      [.12, .10, 1.6], [.30, .22, 1.2], [.52, .08, 1.8], [.72, .18, 1.3], [.88, .09, 1.7],
      [.20, .40, 1.1], [.82, .36, 1.4], [.62, .30, 1.0], [.08, .28, 1.3], [.94, .26, 1.0],
    ];
    for (final s in stars) {
      star.color = Colors.white.withValues(alpha: .35 + (s[2] / 3));
      canvas.drawCircle(Offset(size.width * s[0], size.height * s[1]), s[2], star);
    }
    // Luna / sol.
    final moon = Offset(size.width * .84, size.height * .17);
    canvas.drawCircle(
      moon,
      26,
      Paint()
        ..shader = RadialGradient(colors: [Colors.white.withValues(alpha: .5), Colors.white.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: moon, radius: 26)),
    );
    canvas.drawCircle(moon, 10, Paint()..color = const Color(0xFFFFF7ED));
    // Colinas.
    final hill1 = Path()
      ..moveTo(0, size.height * .78)
      ..quadraticBezierTo(size.width * .30, size.height * .64, size.width * .62, size.height * .76)
      ..quadraticBezierTo(size.width * .84, size.height * .83, size.width, size.height * .72)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(hill1, Paint()..color = const Color(0xFF000000).withValues(alpha: .22));
    final hill2 = Path()
      ..moveTo(0, size.height * .88)
      ..quadraticBezierTo(size.width * .35, size.height * .78, size.width * .7, size.height * .9)
      ..quadraticBezierTo(size.width * .9, size.height * .95, size.width, size.height * .86)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(hill2, Paint()..color = const Color(0xFF000000).withValues(alpha: .35));
    // Halo cálido y sombra bajo la mascota.
    final center = Offset(size.width / 2, size.height * .62);
    canvas.drawCircle(
      center,
      size.shortestSide * .46,
      Paint()
        ..shader = RadialGradient(colors: [low.withValues(alpha: .55), low.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: center, radius: size.shortestSide * .46)),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(size.width / 2, size.height * .9), width: size.width * .42, height: size.height * .06),
      Paint()..color = Colors.black.withValues(alpha: .28),
    );
  }

  @override
  bool shouldRepaint(covariant _PetSceneBackdrop old) => old.baby != baby;
}

/// Viewer 3D del huevo/dragón (HTTP local + ModelViewer).
class PetModelView extends StatefulWidget {
  const PetModelView({
    super.key,
    required this.stage,
    this.height = 160,
    this.interactive = true,
    this.autoRotate = true,
  });

  final String stage;
  final double height;
  final bool interactive;
  final bool autoRotate;

  @override
  State<PetModelView> createState() => _PetModelViewState();
}

class _PetModelViewState extends State<PetModelView> {
  String? _src;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant PetModelView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stage != widget.stage) unawaited(_load());
  }

  Future<void> _load() async {
    final key = PetModelCache.keyForStage(widget.stage);
    if (_src == null && mounted) setState(() => _loading = true);
    // resolveUrl comprueba disco; ensureBabyReady si ya eclosionó y aún no hay GLB.
    final url = widget.stage == 'baby'
        ? await PetModelCache.ensureBabyReady()
        : await PetModelCache.resolveUrl(key);
    if (!mounted) return;
    setState(() {
      _src = url;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final src = _src;
    final viewerReady = src != null && !_loading;
    final viewer = src == null
        ? const SizedBox.shrink()
        : buildPetModelViewer(
            key: ValueKey('pet-${widget.stage}-$src'),
            src: src,
            alt: tr('Mascota de racha'),
            autoRotate: widget.autoRotate,
            cameraControls: widget.interactive,
          );
    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Tx.radiusLg),
        clipBehavior: Clip.hardEdge,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PetStagePoster(stage: widget.stage),
            if (viewerReady)
              Positioned.fill(
                child: widget.interactive ? viewer : IgnorePointer(child: viewer),
              ),
          ],
        ),
      ),
    );
  }
}

/// Burbuja flotante arrastrable con inercia.
class PetFloatingBubble extends StatefulWidget {
  const PetFloatingBubble({super.key, required this.pet, required this.onTap});

  final PetStreak pet;
  final VoidCallback onTap;

  @override
  State<PetFloatingBubble> createState() => _PetFloatingBubbleState();
}

class _PetFloatingBubbleState extends State<PetFloatingBubble> {
  static const _prefsDx = 'pet_bubble_dx';
  static const _prefsDy = 'pet_bubble_dy';
  static const _bubble = 84.0;

  Offset? _offset;
  Offset _velocity = Offset.zero;
  bool _dragging = false;
  double _panTravel = 0;
  Timer? _inertia;
  Size _lastSize = Size.zero;

  @override
  void initState() {
    super.initState();
    _restore();
    unawaited(PetModelCache.warmAssets());
  }

  @override
  void dispose() {
    _inertia?.cancel();
    super.dispose();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final dx = prefs.getDouble(_prefsDx);
    final dy = prefs.getDouble(_prefsDy);
    if (!mounted) return;
    if (dx != null && dy != null) setState(() => _offset = Offset(dx, dy));
  }

  Future<void> _persist(Offset o) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefsDx, o.dx);
    await prefs.setDouble(_prefsDy, o.dy);
  }

  Offset _defaultOffset(Size size) => Offset(size.width - _bubble - 12, 10);

  Offset _clamp(Offset raw, Size size) {
    final maxX = math.max(8.0, size.width - _bubble - 8);
    final maxY = math.max(8.0, size.height - _bubble - 96);
    return Offset(raw.dx.clamp(8.0, maxX), raw.dy.clamp(8.0, maxY));
  }

  void _tickInertia() {
    if (_dragging || _lastSize == Size.zero) return;
    final dt = 1 / 60;
    var next = (_offset ?? _defaultOffset(_lastSize)) + _velocity * dt;
    next = _clamp(next, _lastSize);
    _velocity *= 0.90;
    setState(() => _offset = next);
    if (_velocity.distance < 18) {
      _inertia?.cancel();
      _inertia = null;
      _persist(next);
    }
  }

  void _startInertia() {
    _inertia?.cancel();
    _inertia = Timer.periodic(const Duration(milliseconds: 16), (_) => _tickInertia());
  }

  @override
  Widget build(BuildContext context) {
    final pet = widget.pet;
    if (!pet.showPet) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (!size.width.isFinite || size.width <= 0) return const SizedBox.shrink();
        _lastSize = size;
        final pos = _clamp(_offset ?? _defaultOffset(size), size);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: pos.dx,
              top: pos.dy,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (_) => _panTravel = 0,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (_) {
                    _inertia?.cancel();
                    _inertia = null;
                    _panTravel = 0;
                    setState(() {
                      _dragging = true;
                      _velocity = Offset.zero;
                    });
                  },
                onPanUpdate: (d) {
                  _panTravel += d.delta.distance;
                  setState(() {
                    final base = _offset ?? pos;
                    _offset = _clamp(base + d.delta, size);
                    _velocity = d.delta * 60;
                  });
                },
                  onPanEnd: (d) {
                    final tap = _panTravel < 14;
                    setState(() => _dragging = false);
                    if (tap) {
                      HapticFeedback.selectionClick();
                      widget.onTap();
                    }
                    _velocity = d.velocity.pixelsPerSecond;
                    if (_velocity.distance > 80) {
                      _startInertia();
                    } else {
                      final o = _offset;
                      if (o != null) _persist(o);
                    }
                  },
                  child: AnimatedScale(
                    scale: _dragging ? 1.08 : 1,
                    duration: const Duration(milliseconds: 120),
                    curve: Curves.easeOutCubic,
                    child: Material(
                      color: Colors.transparent,
                      elevation: _dragging ? 10 : 3,
                      shadowColor: Tx.alpha(Tx.purple, .45),
                      borderRadius: BorderRadius.circular(_bubble / 2),
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: _bubble,
                            height: _bubble,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: Tx.brandSoft,
                              border: Border.all(color: Tx.alpha(Tx.purple500, .5), width: 1.5),
                              boxShadow: [
                                BoxShadow(color: Tx.alpha(Tx.purple, .25), blurRadius: 16, offset: const Offset(0, 6)),
                              ],
                            ),
                            clipBehavior: Clip.hardEdge,
                            child: PetModelView(
                              stage: pet.stage,
                              height: _bubble,
                              interactive: false,
                              autoRotate: true,
                            ),
                          ),
                          Positioned(
                            right: -4,
                            bottom: -2,
                            child: PetStreakChip(
                              days: pet.streakDays,
                              compact: true,
                              lit: pet.streakOn || !pet.hatched,
                              showDays: pet.hatched,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class PetInviteCard extends StatelessWidget {
  const PetInviteCard({super.key, required this.pet, required this.onAccept, required this.onDecline});

  final PetStreak pet;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    if (!pet.isInvite || pet.isDeclined || (pet.myAccepted && pet.partnerAccepted)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('¿Quieres criar una mascota conmigo?'), textAlign: TextAlign.center, style: Tx.display(16, weight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            tr('Si ambos aceptan, compartirán un huevo y una racha a tu estilo!!'),
            textAlign: TextAlign.center,
            style: Tx.body(13, color: Tx.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          if (!pet.myAccepted) ...[
            GradientButton(label: tr('Aceptar'), onPressed: onAccept, height: 42),
            const SizedBox(height: 8),
            SoftButton(label: tr('Ahora no'), onPressed: onDecline),
          ] else
            Text(tr('Esperando a que la otra persona acepte…'), textAlign: TextAlign.center, style: Tx.body(13.5, color: Tx.muted)),
        ]),
      ),
    );
  }
}

Future<void> openPetStreakSheet(
  BuildContext context, {
  required int conversationId,
  required PetStreak pet,
  required String partnerName,
  required VoidCallback onUpdated,
}) async {
  PetStreak current = pet;
  unawaited(PetModelCache.warmAssets());
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        Future<void> patch(Map<String, dynamic> body) async {
          try {
            final res = await api.patch('conversations/$conversationId/pet', body);
            current = PetStreak.fromJson(asMap(res.map['pet']));
            setLocal(() {});
            onUpdated();
          } catch (e) {
            if (ctx.mounted) toastError(ctx, e);
          }
        }

        final progress = current.growthNext > 0 ? (current.growthPoints / current.growthNext).clamp(0.0, 1.0) : 0.0;

        return DraggableScrollableSheet(
          initialChildSize: 0.9,
          minChildSize: 0.55,
          maxChildSize: 0.96,
          builder: (_, scroll) => ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            clipBehavior: Clip.hardEdge,
            child: Container(
                decoration: BoxDecoration(
                  // Fondo sólido: BackdropFilter + WebView de model-viewer deja manchas blancas.
                  color: Tx.bg,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  border: Border(top: BorderSide(color: Tx.alpha(Tx.purple500, .25))),
                ),
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                  children: [
                    Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Tx.surface4, borderRadius: BorderRadius.circular(4)))),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
                      decoration: BoxDecoration(
                        gradient: Tx.brandSoft,
                        borderRadius: BorderRadius.circular(Tx.radiusXl),
                        border: Border.all(color: Tx.alpha(Tx.purple500, .28)),
                      ),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            GradientText(current.displayName, style: Tx.display(22, weight: FontWeight.w800)),
                            const SizedBox(height: 4),
                            Text(tr('Con {name}', {'name': partnerName}), style: Tx.body(13, color: Tx.muted)),
                            const SizedBox(height: 10),
                            Row(children: [
                              Text(
                                !current.hatched
                                    ? tr('Huevo incubando')
                                    : (current.streakDays == 1
                                        ? tr('1 día de racha')
                                        : tr('{n} días de racha', {'n': current.streakDays})),
                                style: Tx.body(13, weight: FontWeight.w700, color: Tx.purple500),
                              ),
                              if (current.isActive) ...[
                                const SizedBox(width: 8),
                                PetStreakChip(
                                  days: current.streakDays,
                                  lit: current.streakOn || !current.hatched,
                                  showDays: current.hatched,
                                ),
                              ],
                            ]),
                          ]),
                        ),
                        IconBadgeButton(
                          icon: CupertinoIcons.pencil,
                          onTap: () async {
                            final name = await prompt(ctx, tr('Nombre de la mascota'), hint: tr('Ej. Spark'), initial: current.petName ?? '', action: tr('Guardar'));
                            if (name != null) await patch({'pet_name': name});
                          },
                        ),
                        IconBadgeButton(
                          icon: CupertinoIcons.ellipsis,
                          onTap: () {
                            actionSheet(ctx, [
                              SheetAction(tr('Ocultar mascota del chat'), CupertinoIcons.eye_slash, () => patch({'pet_hidden': true})),
                              SheetAction(tr('Eliminar mascota de racha'), CupertinoIcons.trash, () async {
                                if (!await confirm(ctx, tr('Eliminar mascota'), tr('Se borrará la racha y la mascota compartida.'), action: tr('Eliminar'), destructive: true)) return;
                                try {
                                  await api.delete('conversations/$conversationId/pet');
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  onUpdated();
                                } catch (e) {
                                  if (ctx.mounted) toastError(ctx, e);
                                }
                              }, destructive: true),
                            ], title: tr('Más opciones'));
                          },
                        ),
                      ]),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      height: 268,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(Tx.radiusXl),
                        border: Border.all(color: Tx.alpha(Tx.purple500, .3)),
                        boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .22), blurRadius: 24, offset: const Offset(0, 8))],
                      ),
                      clipBehavior: Clip.hardEdge,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PetModelView(stage: current.stage, height: 268, interactive: true, autoRotate: true),
                          Positioned(
                            left: 12,
                            top: 12,
                            child: IgnorePointer(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Tx.alpha(const Color(0xFF000000), .4),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  current.stage == 'egg' ? tr('Huevo') : tr('Dragón bebé'),
                                  style: Tx.body(11.5, weight: FontWeight.w700, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      current.stage == 'egg'
                          ? tr('Gira y mueve el huevo · eclosiona con 3 días de racha')
                          : tr('Pellizca, arrastra y gira a tu dragón'),
                      textAlign: TextAlign.center,
                      style: Tx.body(13.5, color: Tx.muted, height: 1.35),
                    ),
                    const SizedBox(height: 18),
                    _DragonGameCard(onPlay: () => openPetDragonGame(ctx)),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Tx.surface2,
                        borderRadius: BorderRadius.circular(Tx.radiusLg),
                        border: Border.all(color: Tx.border),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Text(tr('Crecimiento'), style: Tx.display(15, weight: FontWeight.w700)),
                          const Spacer(),
                          Text(tr('Nivel {n}', {'n': current.growthLevel}), style: Tx.body(13, weight: FontWeight.w800, color: Tx.cyan)),
                        ]),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 10,
                                backgroundColor: Tx.surface3,
                                valueColor: AlwaysStoppedAnimation<Color>(Tx.cyan),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('${current.growthPoints}/${current.growthNext}', style: Tx.body(12, weight: FontWeight.w700, color: Tx.muted)),
                        ]),
                      ]),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Tx.surface2,
                        borderRadius: BorderRadius.circular(Tx.radiusLg),
                        border: Border.all(color: Tx.border),
                      ),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        onTap: () => patch({'pet_attention_push': !current.petAttentionPush}),
                        title: Text(tr('Avisos de atención'), style: Tx.body(14.5, weight: FontWeight.w700)),
                        subtitle: Text(
                          tr('Cada 6 horas, si falta cariño, les avisamos a ambos padres (mensaje, emote, Story, post…).'),
                          style: Tx.body(12, color: Tx.muted, height: 1.3),
                        ),
                        trailing: TxSwitch(value: current.petAttentionPush, onChanged: (v) => patch({'pet_attention_push': v})),
                      ),
                    ),
                    if (current.attentionTips.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      Text(tr('Cómo cuidar a tu mascota'), style: Tx.display(16, weight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(
                        tr('Estas ideas aparecen cuando la mascota está activa. Hazlas juntos para subir la racha.'),
                        style: Tx.body(13, color: Tx.muted, height: 1.35),
                      ),
                      const SizedBox(height: 10),
                      for (final tip in current.attentionTips)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                            decoration: BoxDecoration(
                              color: Tx.surface2,
                              borderRadius: BorderRadius.circular(Tx.radiusMd),
                              border: Border.all(color: Tx.border),
                            ),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              TxEmojiText(tip.emoji, style: const TextStyle(fontSize: 22)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(tip.title, style: Tx.body(14, weight: FontWeight.w700)),
                                  const SizedBox(height: 2),
                                  TxEmojiText(tip.body, style: Tx.body(12.5, color: Tx.muted, height: 1.3)),
                                ]),
                              ),
                            ]),
                          ),
                        ),
                    ],
                    const SizedBox(height: 22),
                    Text(tr('Ayuda a tu mascota a crecer'), style: Tx.display(16, weight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    for (final m in current.missions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: m.completed ? Tx.alpha(Tx.cyan, .06) : Tx.surface2,
                            borderRadius: BorderRadius.circular(Tx.radiusMd),
                            border: Border.all(color: m.completed ? Tx.alpha(Tx.cyan, .4) : Tx.border),
                          ),
                          child: Row(children: [
                            Icon(
                              m.completed ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.circle,
                              color: m.completed ? Tx.cyan : Tx.subtle,
                              size: 22,
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: Text(m.label, style: Tx.body(14, weight: FontWeight.w600))),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                gradient: m.completed ? Tx.brandSoft : null,
                                color: m.completed ? null : Tx.surface3,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text('+${m.points}', style: Tx.body(12, weight: FontWeight.w800, color: m.completed ? Tx.purple500 : Tx.cyan)),
                            ),
                          ]),
                        ),
                      ),
                    const SizedBox(height: 18),
                    _StreakMilestoneRow(days: current.streakDays),
                  ],
                ),
            ),
          ),
        );
      },
    ),
  );
}

/// Acceso a THE BATTLE DRAGONS (minijuego oficial) desde la mascota.
class _DragonGameCard extends StatelessWidget {
  const _DragonGameCard({required this.onPlay});
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPlay,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: Tx.brand,
          borderRadius: BorderRadius.circular(Tx.radiusLg),
          border: Border.all(color: Colors.white.withOpacity(.18)),
          boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .38), blurRadius: 22, offset: const Offset(0, 8))],
        ),
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(.16),
              border: Border.all(color: Colors.white.withOpacity(.3)),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(.2), blurRadius: 8)],
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.asset('assets/pet_game/battle_dragons_mark.jpg', fit: BoxFit.cover),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('THE BATTLE DRAGONS', maxLines: 1, style: Tx.display(15.5, weight: FontWeight.w800, color: Colors.white).copyWith(letterSpacing: .4)),
              ),
              const SizedBox(height: 2),
              Text(
                tr('Vuela con tu dragón, junta monedas y sube de nivel.'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Tx.body(12.5, color: Colors.white.withOpacity(.88), height: 1.3),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(40 / 2.6),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(.18), blurRadius: 10, offset: const Offset(0, 4))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(CupertinoIcons.play_fill, size: 14, color: Tx.purple),
              const SizedBox(width: 6),
              Text(tr('Jugar'), maxLines: 1, style: Tx.body(14, weight: FontWeight.w800, color: Tx.purple)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _StreakMilestoneRow extends StatelessWidget {
  const _StreakMilestoneRow({required this.days});

  final int days;

  static Color _tierColor(int target) => switch (target) {
        3 => const Color(0xFFFBBF24),
        10 => const Color(0xFFF97316),
        30 => const Color(0xFFEF4444),
        100 => const Color(0xFFEC4899),
        _ => Tx.purple500,
      };

  @override
  Widget build(BuildContext context) {
    const milestones = [3, 10, 30, 100, 200];
  final next = milestones.firstWhere((m) => days < m, orElse: () => milestones.last);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(tr('Tus insignias de racha'), style: Tx.display(16, weight: FontWeight.w700)),
        const Spacer(),
        if (days < next)
          Text(tr('Siguiente: {n}d', {'n': next}), style: Tx.body(12, weight: FontWeight.w600, color: Tx.muted)),
      ]),
      const SizedBox(height: 14),
      SizedBox(
        height: 118,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: milestones.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final m = milestones[i];
            final unlocked = days >= m;
            final active = !unlocked && m == next;
            final color = _tierColor(m);
            return SizedBox(
              width: 72,
              child: Column(children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: unlocked
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Tx.alpha(color, .35), Tx.alpha(Tx.purple500, .25)],
                          )
                        : null,
                    color: unlocked ? null : Tx.surface3,
                    border: Border.all(
                      width: active ? 2 : 1,
                      color: unlocked ? color : (active ? Tx.purple500 : Tx.border),
                    ),
                    boxShadow: unlocked
                        ? [BoxShadow(color: Tx.alpha(color, .45), blurRadius: 14, offset: const Offset(0, 4))]
                        : null,
                  ),
                  child: Center(
                    child: Icon(
                      CupertinoIcons.flame_fill,
                      size: unlocked ? 26 : 20,
                      color: unlocked ? color : Tx.subtle,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${m}d',
                  style: Tx.body(12, weight: FontWeight.w800, color: unlocked ? Tx.text : (active ? Tx.purple500 : Tx.muted)),
                ),
                if (active)
                  Text(tr('Próxima'), style: Tx.body(10, weight: FontWeight.w600, color: Tx.muted)),
              ]),
            );
          },
        ),
      ),
    ]);
  }
}

/// Barra compacta sobre el composer: tips de cuidado cuando la mascota está activa.
class PetAttentionTipsBar extends StatelessWidget {
  const PetAttentionTipsBar({
    super.key,
    required this.tips,
    required this.onOpen,
    required this.onDismiss,
    this.highlight = false,
  });

  final List<PetAttentionTip> tips;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    if (tips.isEmpty) return const SizedBox.shrink();
    final tip = tips[DateTime.now().hour % tips.length];
    return Material(
      color: highlight ? Tx.alpha(Tx.warning, .12) : Tx.surface1,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: Tx.border))),
          child: Row(children: [
            TxEmojiText(tip.emoji, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  highlight ? tr('La mascota pide atención') : tip.title,
                  style: Tx.body(12.5, weight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                TxEmojiText(tip.body, style: Tx.body(11.5, color: Tx.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: onDismiss,
              icon: Icon(CupertinoIcons.xmark, size: 16, color: Tx.subtle),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Animación de fuego morado al subir la racha / eclosionar.
class PetStreakCelebration extends StatefulWidget {
  const PetStreakCelebration({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<PetStreakCelebration> createState() => _PetStreakCelebrationState();
}

class _PetStreakCelebrationState extends State<PetStreakCelebration> {
  String? _path;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    PetAssets.localPath('streak_fire').then((p) {
      if (mounted) setState(() => _path = p);
      if (p == null) {
        Future.delayed(const Duration(milliseconds: 900), _finish);
      }
    });
  }

  void _finish() {
    if (_done) return;
    _done = true;
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final path = _path;
    return IgnorePointer(
      child: Center(
        child: path == null
            ? TxEmojiText('🔥', style: TextStyle(fontSize: 96, color: Tx.purple500, shadows: [
                Shadow(color: Tx.alpha(Tx.purple, .7), blurRadius: 28),
              ]))
            : ColorFiltered(
                colorFilter: ColorFilter.mode(Tx.purple500, BlendMode.modulate),
                child: SizedBox(
                  width: 220,
                  height: 220,
                  child: Lottie.file(
                    File(path),
                    repeat: false,
                    onLoaded: (c) => Future.delayed(c.duration + const Duration(milliseconds: 120), _finish),
                  ),
                ),
              ),
      ),
    );
  }
}
