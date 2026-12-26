import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../core/appearance.dart';
import '../core/audio.dart';
import '../core/feed_sound.dart';
import '../core/haptics.dart';
import '../core/i18n.dart';
import '../core/routes.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'common.dart';

final _coverTints = <String, Color>{};

Future<Color?> _tintOf(String? url) async {
  if (url == null || url.isEmpty) return null;
  final cached = _coverTints[url];
  if (cached != null) return cached;
  try {
    final file = await DefaultCacheManager().getSingleFile(url);
    final bytes = await file.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 20);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    frame.image.dispose();
    if (data == null) return null;
    var r = 0, g = 0, b = 0, n = 0;
    for (var i = 0; i + 3 < data.lengthInBytes; i += 16) {
      r += data.getUint8(i);
      g += data.getUint8(i + 1);
      b += data.getUint8(i + 2);
      n++;
    }
    if (n == 0) return null;
    final color = Color.fromARGB(255, r ~/ n, g ~/ n, b ~/ n);
    _coverTints[url] = color;
    return color;
  } catch (_) {
    return null;
  }
}

/// Línea de música sobre una foto: título, artista y silencio.
class PostMusicChip extends StatelessWidget {
  const PostMusicChip({super.key, required this.song, required this.soundKey});

  final Song song;
  final String soundKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(60, 8, 16, 0),
      child: Row(children: [
        ListenableBuilder(
          listenable: Listenable.merge([songPlayer, feedSound]),
          builder: (_, __) => IconButton(
            onPressed: () {
              TxHaptic.music();
              feedSound.toggleMute();
            },
            tooltip: feedSound.muted ? tr('Activar la música de las publicaciones') : tr('Silenciar la música de las publicaciones'),
            visualDensity: VisualDensity.compact,
            icon: Icon(feedSound.muted ? CupertinoIcons.speaker_slash_fill : CupertinoIcons.speaker_2_fill, size: 16, color: Tx.muted),
          ),
        ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => openSong(context, song.id, song: song),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: song.title, style: Tx.body(13.5, weight: FontWeight.w700)),
                TextSpan(text: ' · ${song.artistLine}', style: Tx.body(13.5, color: Tx.muted)),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ]),
    );
  }
}

/// Publicación solo con música: portada, disco y, si hay letra, el fragmento resaltado.
class PostMusicDeck extends StatefulWidget {
  const PostMusicDeck({super.key, required this.song, required this.soundKey, this.lyrics = ''});

  final Song song;
  final String soundKey;
  final String lyrics;

  @override
  State<PostMusicDeck> createState() => _PostMusicDeckState();
}

class _PostMusicDeckState extends State<PostMusicDeck> {
  Color? _tint;

  @override
  void initState() {
    super.initState();
    _tint = _coverTints[widget.song.coverUrl];
    _tintOf(widget.song.coverUrl).then((color) {
      if (mounted && color != null) setState(() => _tint = color);
    });
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final lyrics = widget.lyrics;
    final lines = lyrics
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .take(6)
        .toList();
    final tint = _tint;
    return Padding(
      padding: const EdgeInsets.fromLTRB(60, 10, 16, 0),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
        decoration: BoxDecoration(
          color: tint == null ? Tx.surface2 : Color.alphaBlend(Tx.alpha(tint, Tx.isDark ? .28 : .16), Tx.surface2),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tint == null ? Tx.border : Tx.alpha(tint, .35)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            GestureDetector(
              onTap: () => openSong(context, song.id, song: song),
              child: _CoverVinyl(song: song, soundKey: widget.soundKey),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => openSong(context, song.id, song: song),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(15, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(song.artistLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13, color: Tx.muted)),
                ]),
              ),
            ),
            ListenableBuilder(
              listenable: Listenable.merge([songPlayer, feedSound]),
              builder: (_, __) => IconButton(
                onPressed: () {
                  TxHaptic.music();
                  feedSound.toggleMute();
                },
                tooltip: feedSound.muted ? tr('Activar la música de las publicaciones') : tr('Silenciar la música de las publicaciones'),
                icon: Icon(
                  feedSound.muted ? CupertinoIcons.speaker_slash_fill : CupertinoIcons.speaker_2_fill,
                  size: 18,
                  color: Tx.muted,
                ),
              ),
            ),
          ]),
          if (lines.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (var i = 0; i < lines.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: i == 0 ? const Color(0xFFFDE047) : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: i == 0 ? 4 : 0, vertical: i == 0 ? 1 : 0),
                    child: Text(
                      lines[i],
                      style: Tx.body(14.5, height: 1.35, color: i == 0 ? const Color(0xFF1C1917) : Tx.muted, weight: i == 0 ? FontWeight.w600 : FontWeight.w400),
                    ),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => openSong(context, song.id, song: song),
            child: Row(children: [
              Icon(CupertinoIcons.music_note, size: 13, color: Tx.subtle),
              const SizedBox(width: 6),
              Text('${tr('Música')} · ${tr('Escuchar')}', style: Tx.body(12.5, color: Tx.subtle)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _CoverVinyl extends StatefulWidget {
  const _CoverVinyl({required this.song, required this.soundKey});

  final Song song;
  final String soundKey;

  @override
  State<_CoverVinyl> createState() => _CoverVinylState();
}

class _CoverVinylState extends State<_CoverVinyl> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 8));

  @override
  void initState() {
    super.initState();
    songPlayer.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void dispose() {
    songPlayer.removeListener(_sync);
    _spin.dispose();
    super.dispose();
  }

  void _sync() {
    final playing = songPlayer.isPlaying(widget.soundKey) && !Appearance.motionReduced(context);
    if (playing && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!playing && _spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    return SizedBox(
      width: 118,
      height: 72,
      child: Stack(children: [
        Positioned(
          left: 42,
          top: 0,
          child: RotationTransition(
            turns: _spin,
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF111114)),
              child: Center(
                child: ClipOval(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: song.coverUrl == null ? ColoredBox(color: Tx.surface3) : NetImage(song.coverUrl!, fit: BoxFit.cover),
                  ),
                ),
              ),
            ),
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 72,
            height: 72,
            child: song.coverUrl == null
                ? ColoredBox(color: Tx.surface3, child: Icon(CupertinoIcons.music_note, color: Tx.muted))
                : NetImage(song.coverUrl!, fit: BoxFit.cover),
          ),
        ),
      ]),
    );
  }
}

/// Nota corta de solo texto, con el marco discontinuo.
class PostNoteBubble extends StatelessWidget {
  const PostNoteBubble({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(60, 8, 16, 0),
      child: CustomPaint(
        painter: _DashPainter(color: Tx.borderStrong),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: child,
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(22));
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      const dash = 5.0;
      const gap = 4.0;
      while (dist < metric.length) {
        final next = (dist + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.color != color;
}
