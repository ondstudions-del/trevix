import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../core/audio.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/video_tools.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_text.dart';
import '../../widgets/media.dart';
import '../../widgets/story_layers.dart';
import '../post/composer_screen.dart';
import 'reel_camera_screen.dart' show FilterStrip;
import 'reel_draft.dart';

const _songKey = 'reel-camera';

/// Vista previa del reel: el video en bucle con su filtro y, si se grabó con canción, la canción a su compás.
/// «Siguiente» abre el compositor con el reel listo.
class ReelPreviewScreen extends StatefulWidget {
  const ReelPreviewScreen({super.key, required this.draft});

  final ReelDraft draft;

  @override
  State<ReelPreviewScreen> createState() => _ReelPreviewScreenState();
}

class _ReelPreviewScreenState extends State<ReelPreviewScreen> {
  VideoPlayerController? _v;
  bool _failed = false;
  late String? _filter = widget.draft.filter;
  String? _poster;
  bool _next = false;
  DateTime _lastSync = DateTime.fromMillisecondsSinceEpoch(0);

  ReelDraft get _draft => widget.draft;

  @override
  void initState() {
    super.initState();
    _load();
    VideoTools.poster(_draft.path, _draft.seconds).then((p) {
      if (mounted && p != null) setState(() => _poster = p);
    });
  }

  @override
  void dispose() {
    final v = _v;
    _v = null;
    v?.removeListener(_tick);
    releaseVideo(v);
    songPlayer.stop(_songKey);
    super.dispose();
  }

  Future<void> _load() async {
    final v = VideoPlayerController.file(File(_draft.path), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    try {
      await v.initialize();
      await v.setLooping(true);
      if (_draft.songSync) await v.setVolume(0);
      if (!mounted) {
        releaseVideo(v);
        return;
      }
      setState(() => _v = v);
      v.addListener(_tick);
      await _play();
    } catch (_) {
      releaseVideo(v);
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _play() async {
    final v = _v;
    if (v == null) return;
    final song = _draft.song;
    if (_draft.songSync && song != null) {
      final at = v.value.position;
      if (songPlayer.currentKey != _songKey) {
        await songPlayer.prepare(_songKey, song.song.withClip(song.start, math.max(30, (_draft.seconds ?? 30).ceil())), clip: true, at: at);
      } else {
        await songPlayer.seek(at);
      }
      unawaited(songPlayer.resume(_songKey));
    }
    await v.play();
  }

  Future<void> _pause() async {
    await _v?.pause();
    if (_draft.songSync) await songPlayer.pause();
  }

  void _tick() {
    final v = _v;
    if (v == null || !_draft.songSync || !v.value.isPlaying || songPlayer.currentKey != _songKey) return;
    final now = DateTime.now();
    if (now.difference(_lastSync).inMilliseconds < 900) return;
    final drift = (songPlayer.positionNow - v.value.position).inMilliseconds.abs();
    if (drift > 300) {
      _lastSync = now;
      songPlayer.seek(v.value.position);
      if (!songPlayer.playing) songPlayer.resume(_songKey);
    }
  }

  Future<void> _continue() async {
    if (_next) return;
    setState(() => _next = true);
    await _pause();
    final poster = _poster ?? await VideoTools.poster(_draft.path, _draft.seconds);
    if (!mounted) return;
    _draft
      ..filter = _filter
      ..poster = poster;
    setState(() => _next = false);
    final post = await push<Post>(context, ComposerScreen(reel: _draft), fullscreen: true);
    if (!mounted) return;
    if (post != null) {
      Navigator.of(context).pop(post);
    } else {
      await _play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final v = _v;
    final poster = _poster;
    final song = _draft.song;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(fit: StackFit.expand, children: [
          if (v != null)
            GestureDetector(
              onTap: () => v.value.isPlaying ? _pause() : _play(),
              child: filtered(
                _filter,
                FittedBox(
                  fit: v.value.aspectRatio < MediaQuery.sizeOf(context).aspectRatio * 1.25 ? BoxFit.cover : BoxFit.contain,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(width: v.value.size.width, height: v.value.size.height, child: VideoPlayer(v)),
                ),
              ),
            )
          else if (_failed)
            Center(child: Text(tr('No se pudo reproducir el video'), style: TxDark.body(14, color: Colors.white70)))
          else
            const Center(child: CupertinoActivityIndicator(color: Colors.white, radius: 14)),
          Positioned(
            left: 12,
            top: pad.top + 8,
            child: Semantics(
              button: true,
              label: tr('Volver'),
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withAlpha(110)),
                  child: const Icon(CupertinoIcons.chevron_back, color: Colors.white, size: 22),
                ),
              ),
            ),
          ),
          if (_draft.songSync && song != null)
            Positioned(
              left: 60,
              right: 60,
              top: pad.top + 14,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.black.withAlpha(110), borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(CupertinoIcons.music_note_2, color: Colors.white, size: 15),
                    const SizedBox(width: 6),
                    Flexible(
                      child: TxEmojiText(
                        song.song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TxDark.body(13, weight: FontWeight.w700, color: Colors.white),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: pad.bottom + 12,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              FilterStrip(
                value: _filter,
                onChanged: (f) => setState(() => _filter = f),
                thumb: poster != null ? FileImage(File(poster)) : null,
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: GradientButton(label: tr('Siguiente'), loading: _next, onPressed: v == null ? null : _continue),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
