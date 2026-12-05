import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/pet_assets.dart';
import '../../core/pet_model_server.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../models/pet_streak.dart';
import '../../widgets/common.dart';

/// Chip estilo TikTok: 🔥×N en morado.
class PetStreakChip extends StatelessWidget {
  const PetStreakChip({super.key, required this.days, this.compact = false, this.onTap});

  final int days;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (days < 1) return const SizedBox.shrink();
    final child = Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 7, vertical: compact ? 2 : 3),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [Tx.alpha(Tx.purple, .28), Tx.alpha(Tx.purple500, .18)]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Tx.alpha(Tx.purple500, .45)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('🔥', style: TextStyle(fontSize: compact ? 11 : 12, height: 1)),
        const SizedBox(width: 2),
        Text(
          '×$days',
          style: Tx.body(compact ? 11 : 12, weight: FontWeight.w800, color: Tx.purple500),
        ),
      ]),
    );
    if (onTap == null) return child;
    return GestureDetector(onTap: onTap, child: child);
  }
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
  bool _loading = true;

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
    setState(() => _loading = true);
    await PetAssets.ensureLatest();
    final key = widget.stage == 'baby' ? 'baby_dragon' : 'dragon_egg';
    final url = await PetModelServer.urlFor(key);
    if (!mounted) return;
    setState(() {
      _src = url;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final src = _src;
    if (_loading || src == null) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            widget.stage == 'baby' ? '🐉' : '🥚',
            style: TextStyle(fontSize: widget.height * 0.38),
          ),
        ),
      );
    }
    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Tx.radiusLg),
        child: ModelViewer(
          key: ValueKey('${widget.stage}-$src-${widget.interactive}'),
          src: src,
          alt: tr('Mascota de racha'),
          autoRotate: widget.autoRotate,
          cameraControls: widget.interactive,
          disableZoom: !widget.interactive,
          backgroundColor: Colors.transparent,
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
  Timer? _inertia;
  Size _lastSize = Size.zero;

  @override
  void initState() {
    super.initState();
    _restore();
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
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onTap();
                },
                onPanStart: (_) {
                  _inertia?.cancel();
                  _inertia = null;
                  setState(() {
                    _dragging = true;
                    _velocity = Offset.zero;
                  });
                },
                onPanUpdate: (d) {
                  setState(() {
                    _offset = _clamp(pos + d.delta, size);
                    _velocity = d.delta * 60;
                  });
                },
                onPanEnd: (d) {
                  setState(() => _dragging = false);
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
                          ),
                          clipBehavior: Clip.antiAlias,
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
                          child: PetStreakChip(days: pet.streakDays, compact: true),
                        ),
                      ],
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
            tr('Si ambos aceptan, compartirán un huevo y una racha al estilo TikTok.'),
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
  unawaited(PetAssets.ensureLatest());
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
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                decoration: BoxDecoration(
                  color: Tx.alpha(Tx.bg, .92),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  border: Border(top: BorderSide(color: Tx.alpha(Tx.purple500, .25))),
                ),
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                  children: [
                    Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Tx.surface4, borderRadius: BorderRadius.circular(4)))),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(current.displayName, style: Tx.display(22, weight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text(tr('Con {name}', {'name': partnerName}), style: Tx.body(13, color: Tx.muted)),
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
                    const SizedBox(height: 10),
                    Row(children: [
                      Text(
                        current.streakDays == 1 ? tr('1 día de racha') : tr('{n} días de racha', {'n': current.streakDays}),
                        style: Tx.display(26, weight: FontWeight.w800),
                      ),
                      const SizedBox(width: 10),
                      if (current.streakDays > 0) PetStreakChip(days: current.streakDays),
                    ]),
                    const SizedBox(height: 8),
                    Container(
                      height: 260,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(Tx.radiusXl),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Tx.alpha(Tx.purple, .18), Tx.alpha(Tx.cyan, .06), Colors.transparent],
                        ),
                        border: Border.all(color: Tx.alpha(Tx.purple500, .22)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: PetModelView(stage: current.stage, height: 260, interactive: true, autoRotate: true),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      current.stage == 'egg'
                          ? tr('Gira el huevo · eclosiona a los 3 días de racha')
                          : tr('Arrastra y gira a tu dragón'),
                      textAlign: TextAlign.center,
                      style: Tx.body(13, color: Tx.muted),
                    ),
                    const SizedBox(height: 16),
                    Row(children: [
                      Text(tr('{cur}/{max} puntos', {'cur': current.growthPoints, 'max': current.growthNext}), style: Tx.body(13, weight: FontWeight.w600, color: Tx.muted)),
                      const Spacer(),
                      Text(tr('Nivel {n}', {'n': current.growthLevel}), style: Tx.body(13, weight: FontWeight.w700, color: Tx.cyan)),
                    ]),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 10,
                        backgroundColor: Tx.surface3,
                        valueColor: AlwaysStoppedAnimation<Color>(Tx.cyan),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(tr('Ayuda a tu mascota a crecer'), style: Tx.display(16, weight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    for (final m in current.missions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: Tx.surface2,
                            borderRadius: BorderRadius.circular(Tx.radiusMd),
                            border: Border.all(color: m.completed ? Tx.alpha(Tx.cyan, .35) : Tx.border),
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
                                color: Tx.alpha(Tx.cyan, .12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text('+${m.points}', style: Tx.body(12, weight: FontWeight.w800, color: Tx.cyan)),
                            ),
                          ]),
                        ),
                      ),
                    const SizedBox(height: 14),
                    _StreakMilestoneRow(days: current.streakDays),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _StreakMilestoneRow extends StatelessWidget {
  const _StreakMilestoneRow({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    const milestones = [3, 10, 30, 100, 200];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('Tus insignias de racha'), style: Tx.display(16, weight: FontWeight.w700)),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final m in milestones)
            Column(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: m <= days ? Tx.brandSoft : null,
                  color: m <= days ? null : Tx.surface3,
                  border: Border.all(color: m <= days ? Tx.alpha(Tx.purple500, .5) : Tx.border),
                ),
                child: Center(
                  child: Text('🔥', style: TextStyle(fontSize: m <= days ? 20 : 16, color: m <= days ? null : Tx.subtle)),
                ),
              ),
              const SizedBox(height: 6),
              Text('${m}d', style: Tx.body(11, weight: FontWeight.w600, color: m <= days ? Tx.text : Tx.muted)),
            ]),
        ],
      ),
    ]);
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
            ? Text('🔥', style: TextStyle(fontSize: 96, color: Tx.purple500, shadows: [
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
