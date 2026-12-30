import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../core/appearance.dart';
import '../core/audio.dart';
import '../core/feed_sound.dart';
import '../core/format.dart';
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

/// Publicación solo con música: portada difuminada de fondo, controles del fragmento y letra.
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
  bool _moreLyrics = false;
  late final Listenable _sound = Listenable.merge([songPlayer, feedSound]);

  @override
  void initState() {
    super.initState();
    _loadTint();
  }

  @override
  void didUpdateWidget(PostMusicDeck old) {
    super.didUpdateWidget(old);
    if (old.song.coverUrl != widget.song.coverUrl) _loadTint();
  }

  void _loadTint() {
    final url = widget.song.coverUrl;
    _tint = _coverTints[url];
    _tintOf(url).then((color) {
      if (mounted && color != null && widget.song.coverUrl == url) setState(() => _tint = color);
    });
  }

  void _open() => openSong(context, widget.song.id, song: widget.song);

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final still = Appearance.motionReduced(context);
    final tint = _tint ?? Tx.brandColors.core;
    final base = Color.alphaBlend(Tx.alpha(tint, Tx.isDark ? .42 : .2), Tx.surface2);
    final cover = song.coverUrl;
    final lines = widget.lyrics.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    final clip = song.hasClip ? math.max(1, song.clipEnd! - song.clipStart!) : song.duration;
    final meta = [
      if (song.genreLabel.trim().isNotEmpty && song.genre != 'other') song.genreLabel.trim(),
      if (song.duration > 0) clock(song.duration),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(60, 10, 16, 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Tx.radiusLg),
        child: Stack(children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: Stack(fit: StackFit.expand, children: [
                AnimatedContainer(duration: still ? Duration.zero : const Duration(milliseconds: 260), color: base),
                if (cover != null)
                  Opacity(
                    opacity: Tx.isDark ? .55 : .35,
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28, tileMode: TileMode.clamp),
                      child: Transform.scale(scale: 1.3, child: NetImage(cover)),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Tx.alpha(base, Tx.isDark ? .35 : .55),
                        Tx.alpha(Color.alphaBlend(Tx.alpha(tint, Tx.isDark ? .25 : .1), Tx.surface1), Tx.isDark ? .82 : .88),
                      ],
                    ),
                  ),
                ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _open,
                child: Row(children: [
                  _DeckCover(song: song, soundKey: widget.soundKey, sound: _sound, tint: tint),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        _Equalizer(soundKey: widget.soundKey),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(tr('Música').toUpperCase(),
                              maxLines: 1, style: Tx.body(10.5, weight: FontWeight.w700, color: Tx.muted).copyWith(letterSpacing: 1.1)),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      Text(song.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.display(18, height: 1.15)),
                      const SizedBox(height: 3),
                      Row(children: [
                        if (song.isExplicit) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(color: Tx.alpha(Tx.text, .16), borderRadius: BorderRadius.circular(3)),
                            child: Text('E', style: Tx.body(9.5, weight: FontWeight.w800)),
                          ),
                          const SizedBox(width: 5),
                        ],
                        Expanded(
                          child: Text(song.artistLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13.5, weight: FontWeight.w500, color: Tx.muted)),
                        ),
                      ]),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(spacing: 6, runSpacing: 4, children: [
                          for (final m in meta)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(color: Tx.alpha(Tx.text, .1), borderRadius: BorderRadius.circular(6)),
                              child: Text(m, maxLines: 1, style: Tx.body(11, weight: FontWeight.w600, color: Tx.muted)),
                            ),
                        ]),
                      ],
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              ListenableBuilder(
                listenable: _sound,
                builder: (_, __) {
                  final playing = songPlayer.isPlaying(widget.soundKey);
                  final loading = songPlayer.isLoading(widget.soundKey);
                  return Row(children: [
                    Semantics(
                      button: true,
                      label: playing ? tr('Silenciar la música de las publicaciones') : tr('Reproducir'),
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: () {
                          TxHaptic.music();
                          feedSound.toggleFor(widget.soundKey, song);
                        },
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(shape: BoxShape.circle, gradient: Tx.brand),
                          child: loading
                              ? const CupertinoActivityIndicator(color: Colors.white, radius: 9)
                              : Icon(playing ? CupertinoIcons.speaker_2_fill : CupertinoIcons.play_fill, size: 18, color: Colors.white),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: _ClipProgress(soundKey: widget.soundKey, seconds: clip, active: playing)),
                  ]);
                },
              ),
              if (lines.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: Tx.alpha(Tx.isDark ? Colors.black : Colors.white, Tx.isDark ? .28 : .55),
                    borderRadius: BorderRadius.circular(Tx.radiusMd),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(CupertinoIcons.quote_bubble_fill, size: 13, color: Tx.accent),
                      const SizedBox(width: 6),
                      Text(tr('Letra'), style: Tx.body(11.5, weight: FontWeight.w700, color: Tx.muted)),
                    ]),
                    const SizedBox(height: 8),
                    AnimatedSize(
                      duration: still ? Duration.zero : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topLeft,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        for (final line in lines.take(_moreLyrics ? 60 : 4))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(line, style: Tx.body(15, weight: FontWeight.w600, height: 1.35)),
                          ),
                      ]),
                    ),
                    if (lines.length > 4)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _moreLyrics = !_moreLyrics),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(_moreLyrics ? tr('Ver menos') : tr('Ver más'), style: Tx.body(12.5, weight: FontWeight.w700, color: Tx.accent)),
                        ),
                      ),
                  ]),
                ),
              ],
              const SizedBox(height: 10),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _open,
                child: Row(children: [
                  Expanded(child: Text(tr('Escuchar completa'), style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.muted))),
                  Icon(CupertinoIcons.chevron_right, size: 13, color: Tx.muted),
                ]),
              ),
            ]),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Tx.radiusLg),
                  border: Border.all(color: Tx.alpha(Tx.text, Appearance.instance.highContrast ? .5 : .08)),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _DeckCover extends StatelessWidget {
  const _DeckCover({required this.song, required this.soundKey, required this.sound, required this.tint});

  final Song song;
  final String soundKey;
  final Listenable sound;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final still = Appearance.motionReduced(context);
    return ListenableBuilder(
      listenable: sound,
      builder: (_, child) => AnimatedScale(
        scale: songPlayer.isPlaying(soundKey) || still ? 1 : .94,
        duration: still ? Duration.zero : const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        child: child,
      ),
      child: Container(
        width: 104,
        height: 104,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Tx.radiusMd),
          boxShadow: [BoxShadow(color: Tx.alpha(Color.lerp(tint, Colors.black, .5)!, .4), blurRadius: 18, offset: const Offset(0, 8))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Tx.radiusMd),
          child: song.coverUrl == null
              ? DecoratedBox(
                  decoration: BoxDecoration(gradient: Tx.brand),
                  child: const Icon(CupertinoIcons.music_note_2, size: 36, color: Colors.white),
                )
              : NetImage(song.coverUrl!, width: 104, height: 104),
        ),
      ),
    );
  }
}

class _ClipProgress extends StatelessWidget {
  const _ClipProgress({required this.soundKey, required this.seconds, required this.active});

  final String soundKey;
  final int seconds;
  final bool active;

  Widget _bar(Duration at) {
    final total = math.max(1, seconds) * 1000;
    final ms = at.inMilliseconds.clamp(0, total);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          height: 5,
          child: Stack(fit: StackFit.expand, children: [
            ColoredBox(color: Tx.alpha(Tx.text, .14)),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: ms / total,
              child: DecoratedBox(decoration: BoxDecoration(gradient: Tx.brand)),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 5),
      Row(children: [
        Text(clock(ms ~/ 1000), style: Tx.body(11, weight: FontWeight.w500, color: Tx.muted)),
        const Spacer(),
        Text(clock(seconds), style: Tx.body(11, weight: FontWeight.w500, color: Tx.muted)),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (!active) return _bar(Duration.zero);
    return StreamBuilder<Duration>(
      stream: songPlayer.position,
      initialData: songPlayer.positionNow,
      builder: (_, snap) => _bar(songPlayer.currentKey == soundKey ? (snap.data ?? Duration.zero) : Duration.zero),
    );
  }
}

class _Equalizer extends StatefulWidget {
  const _Equalizer({required this.soundKey});

  final String soundKey;

  @override
  State<_Equalizer> createState() => _EqualizerState();
}

class _EqualizerState extends State<_Equalizer> with SingleTickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    songPlayer.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _apply();
  }

  @override
  void dispose() {
    songPlayer.removeListener(_sync);
    _beat.dispose();
    super.dispose();
  }

  void _sync() {
    if (!mounted) return;
    _apply();
    setState(() {});
  }

  void _apply() {
    final playing = songPlayer.isPlaying(widget.soundKey) && !Appearance.motionReduced(context);
    if (playing && !_beat.isAnimating) {
      _beat.repeat();
    } else if (!playing && _beat.isAnimating) {
      _beat.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final playing = songPlayer.isPlaying(widget.soundKey);
    return RepaintBoundary(
      child: CustomPaint(size: const Size(16, 12), painter: _EqualizerPainter(_beat, playing, Tx.accent)),
    );
  }
}

class _EqualizerPainter extends CustomPainter {
  _EqualizerPainter(this.beat, this.playing, this.color) : super(repaint: beat);

  final Animation<double> beat;
  final bool playing;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const bars = 4;
    final w = size.width / (bars * 2 - 1);
    for (var i = 0; i < bars; i++) {
      final wave = (math.sin(beat.value * math.pi * 2 * (i.isEven ? 1 : 2) + i * 1.3) + 1) / 2;
      final h = playing ? size.height * (.3 + .7 * wave) : size.height * .3;
      canvas.drawRRect(RRect.fromLTRBR(i * w * 2, size.height - h, i * w * 2 + w, size.height, const Radius.circular(1.5)), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _EqualizerPainter old) => old.playing != playing || old.color != color;
}

/// Texto de una publicación temporal dentro de una burbuja discontinua.
class PostNoteBubble extends StatelessWidget {
  const PostNoteBubble({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(58, 6, 16, 0),
      child: SizedBox(
        width: double.infinity,
        child: CustomPaint(
          painter: _TemporaryBubblePainter(
            fill: Appearance.instance.liquidGlass
                ? Tx.alpha(Tx.isDark ? Colors.white : Tx.text, Tx.isDark ? .07 : .045)
                : (Tx.isDark ? Tx.surface2 : Tx.surface3),
            border: Tx.alpha(Tx.text, Appearance.instance.highContrast ? .8 : .42),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _TemporaryBubblePainter extends CustomPainter {
  const _TemporaryBubblePainter({required this.fill, required this.border});

  final Color fill;
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final r = math.min(26.0, math.min(w, h) / 2);
    final tailTop = math.min(7.0, r * .35);
    final tailBottom = math.min(19.0, h * .5);
    // Burbuja con una punta superior izquierda que señala al avatar.
    final path = Path()
      ..moveTo(r, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: Radius.circular(r))
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: Radius.circular(r))
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: Radius.circular(r))
      ..lineTo(0, math.max(r, tailBottom))
      ..lineTo(0, tailBottom)
      ..lineTo(-7, tailTop + 1)
      ..lineTo(math.min(r, 10), tailTop * .25)
      ..quadraticBezierTo(math.min(r, 16), 0, r, 0)
      ..close();

    canvas.drawPath(path, Paint()..color = fill);
    final stroke = Paint()
      ..color = border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final metric in path.computeMetrics()) {
      final count = math.max(1, (metric.length / 11).round());
      final step = metric.length / count;
      for (var i = 0; i < count; i++) {
        canvas.drawPath(metric.extractPath(i * step, i * step + step * .58), stroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TemporaryBubblePainter old) => old.fill != fill || old.border != border;
}

/// Icono de burbuja discontinua para el tiempo restante de una publicación temporal.
class TemporaryPostIcon extends StatelessWidget {
  const TemporaryPostIcon({super.key, this.size = 23});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _TemporaryIconPainter(Tx.muted),
      );
}

class _TemporaryIconPainter extends CustomPainter {
  const _TemporaryIconPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final path = Path()
      ..moveTo(7, 3.5)
      ..lineTo(16, 3.5)
      ..quadraticBezierTo(21, 3.5, 21, 8.5)
      ..lineTo(21, 13)
      ..quadraticBezierTo(21, 18, 16, 18)
      ..lineTo(10, 18)
      ..lineTo(5, 21.5)
      ..lineTo(5.5, 17.5)
      ..quadraticBezierTo(3, 16.5, 3, 13)
      ..lineTo(3, 8.5)
      ..quadraticBezierTo(3, 3.5, 7, 3.5)
      ..close();
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final m in path.computeMetrics()) {
      const count = 9;
      final step = m.length / count;
      for (var i = 0; i < count; i++) {
        canvas.drawPath(m.extractPath(i * step, i * step + step * .62), paint);
      }
    }
    final dot = Paint()..color = color;
    for (final x in [8.0, 12.0, 16.0]) {
      canvas.drawCircle(Offset(x, 10.7), 1.15, dot);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TemporaryIconPainter old) => old.color != color;
}
