import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/pet_assets.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../models/pet_streak.dart';
import '../../widgets/common.dart';

class PetStreakFireBadge extends StatelessWidget {
  const PetStreakFireBadge({super.key, required this.days, required this.onTap});

  final int days;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (days < 1) return const SizedBox.shrink();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Tx.alpha(Tx.warning, .15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Tx.alpha(Tx.warning, .35)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(CupertinoIcons.flame_fill, size: 16, color: Tx.warning),
          const SizedBox(width: 4),
          Text('×$days', style: Tx.body(13, weight: FontWeight.w800, color: Tx.warning)),
        ]),
      ),
    );
  }
}

class PetModelView extends StatelessWidget {
  const PetModelView({super.key, required this.stage, this.height = 160});

  final String stage;
  final double height;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: PetAssets.localPath(stage == 'baby' ? 'baby_dragon' : 'dragon_egg'),
      builder: (context, snap) {
        final path = snap.data;
        if (path == null) {
          return SizedBox(
            height: height,
            child: Center(child: Icon(CupertinoIcons.cube_box, size: 48, color: Tx.muted)),
          );
        }
        return SizedBox(
          height: height,
          child: ModelViewer(
            key: ValueKey(path),
            src: PetAssets.modelSrc(path),
            alt: tr('Mascota de racha'),
            autoRotate: true,
            cameraControls: true,
            disableZoom: false,
            backgroundColor: Colors.transparent,
          ),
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

class PetChatStrip extends StatelessWidget {
  const PetChatStrip({super.key, required this.pet, required this.onTap});

  final PetStreak pet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!pet.showPet) return const SizedBox.shrink();
    return Material(
      color: Tx.alpha(Tx.purple, .06),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
          child: Row(children: [
            SizedBox(width: 72, height: 72, child: PetModelView(stage: pet.stage, height: 72)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(pet.displayName, style: Tx.body(15, weight: FontWeight.w700)),
                Text(
                  pet.stage == 'egg' ? tr('Huevo · {n} días de racha', {'n': pet.streakDays}) : tr('Dragón bebé · {n} días', {'n': pet.streakDays}),
                  style: Tx.body(12.5, color: Tx.muted),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: pet.growthNext > 0 ? (pet.growthPoints / pet.growthNext).clamp(0.0, 1.0) : 0,
                    minHeight: 6,
                    backgroundColor: Tx.surface3,
                    valueColor: AlwaysStoppedAnimation<Color>(Tx.cyan),
                  ),
                ),
              ]),
            ),
            if (pet.streakDays > 0) PetStreakFireBadge(days: pet.streakDays, onTap: onTap),
          ]),
        ),
      ),
    );
  }
}

Future<void> openPetStreakSheet(BuildContext context, {required int conversationId, required PetStreak pet, required String partnerName, required VoidCallback onUpdated}) async {
  PetStreak current = pet;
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

        return DraggableScrollableSheet(
          initialChildSize: 0.88,
          minChildSize: 0.55,
          maxChildSize: 0.95,
          builder: (_, scroll) => Container(
            decoration: BoxDecoration(color: Tx.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(22))),
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Tx.surface4, borderRadius: BorderRadius.circular(4)))),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: Text(current.displayName, style: Tx.display(20, weight: FontWeight.w700))),
                  IconBadgeButton(icon: CupertinoIcons.pencil, onTap: () async {
                    final name = await prompt(ctx, tr('Nombre de la mascota'), hint: tr('Ej. Spark'), initial: current.petName ?? '', action: tr('Guardar'));
                    if (name != null) await patch({'pet_name': name});
                  }),
                  IconBadgeButton(icon: CupertinoIcons.ellipsis, onTap: () {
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
                  }),
                ]),
                Text(tr('Con {name}', {'name': partnerName}), style: Tx.body(13, color: Tx.muted)),
                const SizedBox(height: 8),
                Text(
                  current.streakDays == 1 ? tr('1 día de racha') : tr('{n} días de racha', {'n': current.streakDays}),
                  style: Tx.display(28, weight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                PetModelView(stage: current.stage, height: 200),
                const SizedBox(height: 8),
                Text(tr('{cur}/{max} puntos de crecimiento', {'cur': current.growthPoints, 'max': current.growthNext}), style: Tx.body(13, color: Tx.muted)),
                const SizedBox(height: 16),
                Text(tr('Ayuda a tu mascota a crecer'), style: Tx.display(16, weight: FontWeight.w700)),
                const SizedBox(height: 8),
                for (final m in current.missions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Panel(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(children: [
                        Icon(m.completed ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle, color: m.completed ? Tx.cyan : Tx.subtle, size: 22),
                        const SizedBox(width: 10),
                        Expanded(child: Text(m.label, style: Tx.body(14, weight: FontWeight.w600))),
                        Text('+${m.points}', style: Tx.body(13, weight: FontWeight.w700, color: Tx.cyan)),
                      ]),
                    ),
                  ),
                const SizedBox(height: 12),
                _StreakMilestoneRow(days: current.streakDays),
              ],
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
      const SizedBox(height: 10),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final m in milestones)
            Column(children: [
              Icon(CupertinoIcons.flame_fill, size: m <= days ? 26 : 20, color: _milestoneColor(m, days)),
              const SizedBox(height: 4),
              Text('${m}d', style: Tx.body(11, color: Tx.muted)),
            ]),
        ],
      ),
    ]);
  }

  Color _milestoneColor(int target, int current) {
    if (current < target) return Tx.subtle;
    return switch (target) {
      3 => const Color(0xFFFBBF24),
      10 => const Color(0xFFF97316),
      30 => const Color(0xFFEF4444),
      100 => const Color(0xFFEC4899),
      _ => Tx.purple500,
    };
  }
}

/// Animación breve al subir la racha (Lottie local).
class PetStreakCelebration extends StatefulWidget {
  const PetStreakCelebration({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<PetStreakCelebration> createState() => _PetStreakCelebrationState();
}

class _PetStreakCelebrationState extends State<PetStreakCelebration> {
  String? _path;

  @override
  void initState() {
    super.initState();
    PetAssets.localPath('streak_fire').then((p) {
      if (mounted) setState(() => _path = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final path = _path;
    if (path == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: Center(
        child: SizedBox(
          width: 180,
          height: 180,
          child: Lottie.file(
            File(path),
            repeat: false,
            onLoaded: (c) => Future.delayed(c.duration, widget.onDone),
          ),
        ),
      ),
    );
  }
}