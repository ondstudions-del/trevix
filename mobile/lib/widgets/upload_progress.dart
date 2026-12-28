import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../core/appearance.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import 'liquid_glass.dart';

enum UploadKind { post, story, reel }

enum UploadStage { preparing, uploading, finalizing, published, failed }

class UploadStatus {
  const UploadStatus({
    required this.kind,
    required this.stage,
    this.progress = 0,
    this.thumbnail,
    this.error,
    this.openDraft,
    this.userId,
  });

  final UploadKind kind;
  final UploadStage stage;
  final double progress;
  final String? thumbnail;
  final String? error;
  final Future<void> Function(BuildContext context)? openDraft;
  final int? userId;

  UploadStatus copyWith({
    UploadStage? stage,
    double? progress,
    String? thumbnail,
    String? error,
    Future<void> Function(BuildContext context)? openDraft,
  }) =>
      UploadStatus(
        kind: kind,
        stage: stage ?? this.stage,
        progress: progress ?? this.progress,
        thumbnail: thumbnail ?? this.thumbnail,
        error: error ?? this.error,
        openDraft: openDraft ?? this.openDraft,
        userId: userId,
      );
}

/// Estado de una subida. El 100 % solo se muestra cuando el servidor confirma la publicación.
class UploadTracker extends ValueNotifier<UploadStatus?> {
  UploadTracker() : super(null);

  Timer? _timer;
  int _generation = 0;

  int start({required UploadKind kind, String? thumbnail, int? userId}) {
    _timer?.cancel();
    final gen = ++_generation;
    value = UploadStatus(kind: kind, stage: UploadStage.preparing, thumbnail: thumbnail, userId: userId);
    return gen;
  }

  bool _active(int gen) {
    final v = value;
    return gen == _generation && v != null && v.stage != UploadStage.published && v.stage != UploadStage.failed;
  }

  void setThumbnail(int gen, String? path) {
    if (path == null || gen != _generation || value == null) return;
    value = value!.copyWith(thumbnail: path);
  }

  void uploading(int gen) {
    if (!_active(gen)) return;
    value = value!.copyWith(stage: UploadStage.uploading);
  }

  void transfer(int gen, double p) {
    if (!_active(gen)) return;
    final v = p.clamp(0.0, 1.0).toDouble();
    if (v >= .999) {
      finalizing(gen);
    } else {
      value = value!.copyWith(stage: UploadStage.uploading, progress: v * .95);
    }
  }

  void finalizing(int gen) {
    if (!_active(gen)) return;
    value = value!.copyWith(stage: UploadStage.finalizing, progress: .95);
  }

  void success(int gen) {
    if (gen != _generation || value == null) return;
    _timer?.cancel();
    value = value!.copyWith(stage: UploadStage.published, progress: 1);
    _timer = Timer(const Duration(milliseconds: 2600), () {
      if (gen == _generation) value = null;
    });
  }

  void fail(int gen, String error, {Future<void> Function(BuildContext context)? openDraft}) {
    if (gen != _generation || value == null) return;
    _timer?.cancel();
    value = value!.copyWith(stage: UploadStage.failed, error: error, openDraft: openDraft);
  }

  void dismiss() {
    _timer?.cancel();
    _generation++;
    value = null;
  }
}

/// Conserva la miniatura antes de borrar el borrador del que salió la publicación.
Future<void> preserveUploadThumbnail(UploadTracker tracker, int gen) async {
  final path = tracker.value?.thumbnail;
  if (path == null) return;
  try {
    final dir = await getTemporaryDirectory();
    final name = path.split(RegExp(r'[\\/]')).last;
    final copy = await File(path).copy('${dir.path}/upload_thumb_${DateTime.now().microsecondsSinceEpoch}_$name');
    tracker.setThumbnail(gen, copy.path);
  } catch (_) {}
}

final postUpload = UploadTracker();
final storyUpload = UploadTracker();

/// Barras de carga del inicio: publicaciones, reels e historias.
class UploadProgressList extends StatelessWidget {
  const UploadProgressList({super.key, this.userId});

  final int? userId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([postUpload, storyUpload, Appearance.instance]),
      builder: (context, _) {
        final reduced = Appearance.motionReduced(context);
        final items = <(UploadTracker, UploadStatus)>[
          for (final t in [postUpload, storyUpload])
            if (t.value != null && (t.value!.userId == null || userId == null || t.value!.userId == userId))
              (t, t.value!),
        ];
        return AnimatedSize(
          duration: reduced ? Duration.zero : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                  child: UploadProgressBar(status: item.$2, onDismiss: item.$1.dismiss),
                ),
            ],
          ),
        );
      },
    );
  }
}

class UploadProgressBar extends StatelessWidget {
  const UploadProgressBar({super.key, required this.status, this.onDismiss});

  final UploadStatus status;
  final VoidCallback? onDismiss;

  String get _title => switch (status.kind) {
        UploadKind.post => tr('Publicación'),
        UploadKind.story => tr('Historia'),
        UploadKind.reel => tr('Reel'),
      };

  IconData get _icon => switch (status.kind) {
        UploadKind.post => CupertinoIcons.square_pencil,
        UploadKind.story => CupertinoIcons.circle_grid_hex,
        UploadKind.reel => CupertinoIcons.film,
      };

  String get _stage => switch (status.stage) {
        UploadStage.preparing => tr('Preparando…'),
        UploadStage.uploading => tr('Subiendo…'),
        UploadStage.finalizing => tr('Finalizando…'),
        UploadStage.published => status.kind == UploadKind.story
            ? tr('Publicada')
            : status.kind == UploadKind.post
                ? tr('Publicada')
                : tr('Publicado'),
        UploadStage.failed => tr('No se pudo publicar'),
      };

  @override
  Widget build(BuildContext context) {
    final reduced = Appearance.motionReduced(context);
    final duration = reduced ? Duration.zero : const Duration(milliseconds: 260);
    final failed = status.stage == UploadStage.failed;
    final done = status.stage == UploadStage.published;
    final fallback = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(gradient: Tx.brand),
      child: Icon(_icon, color: Colors.white, size: 21),
    );
    final thumb = status.thumbnail;

    final content = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: status.progress.clamp(0.0, 1.0).toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, animated, _) {
        final pct = done ? 100 : (animated * 100).round().clamp(0, 99);
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(Tx.radiusSm),
              child: SizedBox(
                width: 44,
                height: 44,
                child: thumb == null
                    ? fallback
                    : Image.file(
                        File(thumb),
                        fit: BoxFit.cover,
                        cacheWidth: 160,
                        gaplessPlayback: true,
                        errorBuilder: (_, __, ___) => fallback,
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(14.5, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                AnimatedSwitcher(
                  duration: reduced ? Duration.zero : const Duration(milliseconds: 180),
                  child: Text(
                    failed ? (status.error ?? _stage) : _stage,
                    key: ValueKey(status.stage),
                    maxLines: failed ? 3 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tx.body(12.5, color: failed ? Tx.danger : (done ? Tx.success : Tx.onGlassMuted)),
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            if (done)
              const Icon(CupertinoIcons.checkmark_circle_fill, color: Tx.success, size: 23)
            else if (!failed)
              Text('$pct %', style: Tx.body(13, weight: FontWeight.w600, color: Tx.onGlassMuted)),
            if (failed && onDismiss != null)
              IconButton(
                tooltip: tr('Cerrar'),
                visualDensity: VisualDensity.compact,
                onPressed: onDismiss,
                icon: Icon(CupertinoIcons.xmark, size: 17, color: Tx.onGlassMuted),
              ),
          ]),
          if (!failed) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 4,
                child: Stack(fit: StackFit.expand, children: [
                  ColoredBox(color: Tx.surface4),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: animated.clamp(0.0, 1.0).toDouble(),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: done ? null : Tx.brand,
                        color: done ? Tx.success : null,
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ],
          if (failed && status.openDraft != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () async {
                  final open = status.openDraft!;
                  onDismiss?.call();
                  await open(context);
                },
                child: Text(tr('Abrir borrador'), style: Tx.body(13.5, weight: FontWeight.w600, color: Tx.accent)),
              ),
            ),
        ]);
      },
    );

    final semantic = Semantics(
      liveRegion: done || failed,
      label: '$_title. $_stage',
      child: content,
    );
    const padding = EdgeInsets.all(12);
    if (Appearance.instance.liquidGlass) {
      return LiquidGlassPane(
        borderRadius: BorderRadius.circular(Tx.radiusLg),
        frosted: true,
        dark: Tx.isDark,
        fill: Tx.alpha(Tx.surface1, .72),
        padding: padding,
        child: semantic,
      );
    }
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Tx.surface1,
        borderRadius: BorderRadius.circular(Tx.radiusLg),
        border: Border.all(color: failed ? Tx.alpha(Tx.danger, .4) : Tx.border),
      ),
      child: semantic,
    );
  }
}
