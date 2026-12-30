import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../core/audio.dart';
import '../core/device.dart';
import '../core/i18n.dart';
import '../core/nav.dart';
import '../core/network.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'common.dart';
import 'story_layers.dart' show filtered;

/// Libera un reproductor cuando su VideoPlayer ya no se dibuja: liberarlo antes cierra la app en iOS.
void releaseVideo(VideoPlayerController? v) {
  if (v == null) return;
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      if (v.value.isInitialized) await v.pause();
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 300));
    try {
      await v.dispose();
    } catch (_) {}
  });
  WidgetsBinding.instance.scheduleFrame();
}

/// «1:05» a partir de segundos.
String clockText(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// Primer fotograma de un video remoto, para los videos publicados antes de que existieran las miniaturas.
class VideoFrame extends StatefulWidget {
  const VideoFrame({super.key, required this.url, this.fit = BoxFit.cover});

  final String url;
  final BoxFit fit;

  @override
  State<VideoFrame> createState() => _VideoFrameState();
}

class _VideoFrameState extends State<VideoFrame> {
  VideoPlayerController? _c;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = VideoPlayerController.networkUrl(Uri.parse(widget.url), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    try {
      await c.initialize();
      await c.setVolume(0);
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _c = c);
    } catch (_) {
      await c.dispose();
    }
  }

  @override
  void dispose() {
    releaseVideo(_c);
    _c = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null || !c.value.isInitialized) return const ColoredBox(color: Color(0xFF0B0B12));
    final size = c.value.size;
    return ClipRect(
      child: FittedBox(
        fit: widget.fit,
        child: SizedBox(width: size.width, height: size.height, child: VideoPlayer(c)),
      ),
    );
  }
}

/// Miniatura de un video: su póster o, si no tiene, su primer fotograma.
class VideoPoster extends StatelessWidget {
  const VideoPoster({super.key, required this.media, this.fit = BoxFit.cover});

  final Media media;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final poster = media.posterUrl;
    // Sin póster: placeholder estático (evitar VideoFrame/network player por cada miniatura).
    return filtered(
      media.filter,
      poster != null
          ? NetImage(poster, fit: fit)
          : const ColoredBox(
              color: Color(0xFF0B0B12),
              child: Center(child: Icon(CupertinoIcons.play_fill, color: Colors.white54, size: 28)),
            ),
    );
  }
}

/// Video dentro de una tarjeta: miniatura con botón de reproducir, duración y la etiqueta «Reel».
class ReelThumb extends StatelessWidget {
  const ReelThumb({super.key, required this.media, required this.onTap, this.onDoubleTap});

  final Media media;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;

  @override
  Widget build(BuildContext context) {
    final duration = media.duration;
    return GestureDetector(
      onTap: onTap,
      onDoubleTap: onDoubleTap,
      child: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Colors.black),
        VideoPoster(media: media),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x59000000), Color(0x00000000), Color(0x00000000), Color(0x8C000000)],
              stops: [0, .28, .62, 1],
            ),
          ),
        ),
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withAlpha(90),
              border: Border.all(color: Colors.white.withAlpha(150), width: 1.5),
            ),
            child: const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Icon(CupertinoIcons.play_fill, color: Colors.white, size: 30),
            ),
          ),
        ),
        Positioned(
          left: 12,
          top: 12,
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
            decoration: BoxDecoration(color: Colors.black.withAlpha(120), borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const TxIcon(TxGlyph.reels, size: 14, color: Colors.white, stroke: 2.2),
              const SizedBox(width: 5),
              Text('Reel', style: TxDark.body(12, weight: FontWeight.w700, color: Colors.white)),
            ]),
          ),
        ),
        if (duration != null && duration > 0)
          Positioned(
            right: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Colors.black.withAlpha(140), borderRadius: BorderRadius.circular(8)),
              child: Text(clockText(duration), style: TxDark.body(12, weight: FontWeight.w600, color: Colors.white)),
            ),
          ),
      ]),
    );
  }
}

/// Galería de una publicación: una imagen, un video o un carrusel con indicadores.
/// Con [onVideoTap], el video se muestra como miniatura de Reel y al tocarlo se abre Reels.
class MediaGallery extends StatefulWidget {
  const MediaGallery({super.key, required this.media, this.onDoubleTap, this.onVideoTap, this.onImageTap, this.radius = 18, this.maxHeight, this.autoplay = false});

  final List<Media> media;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onVideoTap;

  /// Abre el visor propio de la publicación con el índice de la imagen tocada.
  final ValueChanged<int>? onImageTap;
  final double radius;

  /// Tope de alto en el feed: la foto o el video queda más chico y con la curvatura de Threads.
  final double? maxHeight;

  /// En el feed, el video se reproduce en silencio mientras la publicación está a la vista.
  final bool autoplay;

  /// Marco admitido para una sola pieza: de 1:2 (vertical) a 3:1 (panorámica).
  static const minFrame = .5, maxFrame = 3.0;

  /// Marco común del carrusel: de 3:4 a 1.91:1.
  static const minCarousel = .75, maxCarousel = 1.91;

  /// Topes de alto compactos del feed y de las publicaciones compartidas.
  static const feedMaxHeight = 400.0, sharedMaxHeight = 320.0;

  /// Precarga la imagen o el póster y guarda su proporción si el servidor no la envió.
  static void prefetch(BuildContext context, Media m) {
    final source = m.isVideo ? m.posterUrl : m.url;
    final provider = NetImage.providerFor(context, source);
    if (provider == null || !_MediaGalleryState._prefetched.add(m.url)) return;
    final seen = _MediaGalleryState._prefetched;
    if (seen.length > 400) seen.remove(seen.first);
    final measure = !_MediaGalleryState._known(m);
    final stream = provider.resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      stream.removeListener(listener);
      final w = info.image.width, h = info.image.height;
      if (measure && w > 0 && h > 0) _MediaGalleryState._measured[m.url] = w / h;
      info.dispose();
    }, onError: (_, __) {
      stream.removeListener(listener);
      seen.remove(m.url);
    });
    stream.addListener(listener);
  }

  @override
  State<MediaGallery> createState() => _MediaGalleryState();
}

class _MediaGalleryState extends State<MediaGallery> {
  static const _fraction = 0.86, _gap = 8.0;

  /// Página vista de cada carrusel, para recuperarla al volver a la publicación.
  static final Map<String, int> _seenPages = {};

  String get _pageKey => widget.media.isEmpty || widget.media.first.url.isEmpty ? '' : '${widget.media.first.url}#${widget.media.length}';

  late int _index = (_seenPages[_pageKey] ?? 0).clamp(0, math.max(0, widget.media.length - 1));
  late final PageController _pages = PageController(viewportFraction: _fraction, initialPage: _index);

  void _pageChanged(int i) {
    final key = _pageKey;
    if (key.isNotEmpty) {
      if (_seenPages.length > 300) _seenPages.remove(_seenPages.keys.first);
      _seenPages[key] = i;
    }
    setState(() => _index = i);
  }

  /// Proporción real de imágenes y videos sin medidas en el servidor, por URL.
  static final Map<String, double> _measured = {};
  static final Set<String> _probing = {};
  static final Set<String> _prefetched = {};
  bool _started = false;

  static bool _known(Media m) => ((m.width ?? 0) > 0 && (m.height ?? 0) > 0) || _measured.containsKey(m.url);

  @override
  void initState() {
    super.initState();
    DataSaver.instance.addListener(_saverChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _measureFirst();
  }

  void _saverChanged() {
    if (mounted && widget.autoplay) setState(() {});
  }

  @override
  void dispose() {
    DataSaver.instance.removeListener(_saverChanged);
    _pages.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MediaGallery old) {
    super.didUpdateWidget(old);
    if (old.media.length != widget.media.length || old.media.isEmpty || widget.media.isEmpty || old.media.first.url != widget.media.first.url) {
      _measureFirst();
      if (widget.media.isNotEmpty) {
        _index = (_seenPages[_pageKey] ?? 0).clamp(0, widget.media.length - 1);
        if (_pages.hasClients) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _pages.hasClients) _pages.jumpToPage(_index);
          });
        }
      }
    }
  }

  double? _real(Media m) {
    final w = m.width, h = m.height;
    if (w != null && h != null && w > 0 && h > 0) return w / h;
    return _measured[m.url];
  }

  double _frame(Media m) => (_real(m) ?? m.aspect).clamp(MediaGallery.minFrame, MediaGallery.maxFrame).toDouble();

  void _remember(String url, double ratio) {
    if (ratio <= 0 || !ratio.isFinite) return;
    final before = _measured[url];
    if (before != null && (before - ratio).abs() < .01) return;
    _measured[url] = ratio;
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  void _measureFirst() {
    if (widget.media.isEmpty) return;
    final m = widget.media.first;
    if (m.url.isEmpty || _real(m) != null || !m.url.startsWith('http')) return;
    if (m.isVideo) {
      final poster = m.posterUrl;
      if (poster != null && poster.startsWith('http')) {
        _measureImage(m.url, poster);
      } else if (!(widget.autoplay && widget.onVideoTap != null) && !DataSaver.instance.active && _probing.add(m.url)) {
        unawaited(_probeVideo(m.url));
      }
    } else {
      _measureImage(m.url, m.url);
    }
  }

  void _measureImage(String key, String source) {
    final provider = NetImage.providerFor(context, source) ?? CachedNetworkImageProvider(source);
    final stream = provider.resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      stream.removeListener(listener);
      final w = info.image.width, h = info.image.height;
      info.dispose();
      if (w <= 0 || h <= 0) return;
      _remember(key, w / h);
    }, onError: (_, __) => stream.removeListener(listener));
    stream.addListener(listener);
  }

  Future<void> _probeVideo(String url) async {
    final c = VideoPlayerController.networkUrl(Uri.parse(url), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    try {
      await c.initialize().timeout(const Duration(seconds: 12));
      final s = c.value.size;
      if (s.width > 0 && s.height > 0) _remember(url, s.width / s.height);
    } catch (_) {
    } finally {
      _probing.remove(url);
      unawaited(c.dispose().catchError((_) {}));
    }
  }

  Widget _image(Media m, double frame) {
    final real = _real(m);
    final image = filtered(m.filter, NetImage(m.url, fit: BoxFit.cover));
    if (real == null || (real - frame).abs() < .06) return image;
    return Stack(fit: StackFit.expand, children: [
      ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22, tileMode: TileMode.decal),
        child: Opacity(opacity: .55, child: NetImage(m.url, fit: BoxFit.cover)),
      ),
      filtered(m.filter, NetImage(m.url, fit: BoxFit.contain)),
    ]);
  }

  void _openImage(int i) {
    final index = _imageIndex(i);
    final custom = widget.onImageTap;
    if (custom != null) {
      custom(index);
      return;
    }
    pushFade(context, MediaViewer(media: widget.media.where((x) => !x.isVideo).toList(), initial: index));
  }

  @override
  Widget build(BuildContext context) {
    final media = widget.media;
    if (media.isEmpty) return const SizedBox.shrink();
    final first = media.first;
    final onVideoTap = widget.onVideoTap;
    final carousel = media.length > 1;
    final ratio = carousel
        ? (_real(first) ?? first.aspect).clamp(MediaGallery.minCarousel, MediaGallery.maxCarousel).toDouble()
        : _frame(first);
    Widget item(Media m, int i) => m.isVideo
        ? (onVideoTap != null && widget.autoplay && !DataSaver.instance.active
            ? FeedAutoVideo(
                media: m,
                onTap: onVideoTap,
                onDoubleTap: widget.onDoubleTap,
                fill: carousel,
                onAspect: i == 0 && _real(m) == null ? (r) => _remember(m.url, r) : null,
              )
            : onVideoTap != null || !widget.autoplay
                ? ReelThumb(media: m, onTap: onVideoTap ?? () {}, onDoubleTap: widget.onDoubleTap)
                : InlineVideo(url: m.url, aspect: ratio, fill: carousel))
        : GestureDetector(
            onTap: () => _openImage(i),
            onDoubleTap: widget.onDoubleTap,
            child: carousel ? filtered(m.filter, NetImage(m.url, fit: BoxFit.cover)) : _image(m, ratio),
          );

    return LayoutBuilder(builder: (context, box) {
      final available = box.maxWidth.isFinite ? box.maxWidth : MediaQuery.sizeOf(context).width;
      final cap = widget.maxHeight ?? double.infinity;
      // Sin Align: en una columna el alto llega infinito y Align revienta el feed.
      if (!carousel) {
        var width = available;
        var height = width / ratio;
        if (height > cap) {
          height = cap;
          width = math.min(available, height * ratio);
        }
        return SizedBox(
          width: width,
          height: height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.radius),
            child: ColoredBox(color: Tx.surface3, child: item(first, 0)),
          ),
        );
      }

      // Carrusel: ocupa todo el ancho y cada pieza llena el mismo marco.
      final pageWidth = math.max(1.0, (available + _gap) * _fraction - _gap);
      final height = math.min(cap, pageWidth / ratio);
      final current = _index.clamp(0, media.length - 1);
      return SizedBox(
        width: available,
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.radius),
          child: Stack(children: [
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            right: -_gap,
            child: PageView.builder(
              controller: _pages,
              padEnds: false,
              itemCount: media.length,
              onPageChanged: _pageChanged,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.only(right: _gap),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(widget.radius),
                  child: Stack(fit: StackFit.expand, children: [
                    ColoredBox(color: Tx.surface3, child: item(media[i], i)),
                    if (i == current)
                      Positioned(
                        top: 10,
                        right: 10,
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(color: Colors.black.withAlpha(140), borderRadius: BorderRadius.circular(12)),
                            child: Text('${current + 1}/${media.length}', style: Tx.body(12, weight: FontWeight.w600, color: Colors.white)),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 10,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(media.length, (i) {
                  final active = i == current;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: active ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: active ? Colors.white : Colors.white.withAlpha(120),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  );
                }),
              ),
            ),
          ),
        ]),
        ),
      );
    });
  }

  int _imageIndex(int i) {
    var n = 0;
    for (var k = 0; k < i; k++) {
      if (!widget.media[k].isVideo) n++;
    }
    return n;
  }
}

/// Un solo video del feed suena en silencio: el que está más centrado en pantalla.
class FeedVideoFocus {
  static final _items = <_FeedAutoVideoState>{};

  static void watch(_FeedAutoVideoState item) => _items.add(item);

  static void forget(_FeedAutoVideoState item) {
    _items.remove(item);
    sync();
  }

  static void sync() {
    _FeedAutoVideoState? best;
    var score = 0.0;
    for (final item in _items) {
      final visible = item.visibility;
      if (visible > score) {
        score = visible;
        best = item;
      }
    }
    for (final item in _items) {
      item.setActive(identical(item, best) && score >= 0.55);
    }
  }
}

/// Préstamo del reproductor del feed a Reels: el mismo video continúa sin volver a cargar.
class FeedVideoHandoff {
  FeedVideoHandoff._(this._feed, this.controller, this.url, {this.ready}) : _source = _feed;

  _FeedAutoVideoState? _feed;
  _FeedAutoVideoState? _source;
  final VideoPlayerController controller;
  final String url;

  /// Carga que el feed ya había empezado. Devuelve false si esa carga falla.
  final Future<bool>? ready;
  bool _claimed = false;
  bool _finished = false;

  static FeedVideoHandoff? _pending;

  static FeedVideoHandoff? take(Post? start) {
    final h = _pending;
    if (h == null || start == null) return null;
    final video = start.media.where((m) => m.isVideo).firstOrNull;
    if (video == null || video.url != h.url) return null;
    _pending = null;
    return h;
  }

  VideoPlayerController? claim(String url) {
    if (url != this.url) return null;
    if (_finished) {
      // Volver al mismo reel: se toma otra vez el reproductor del feed si sigue ahí.
      final feed = _source;
      final c = feed?._c;
      if (feed == null || !feed.mounted || feed._loan != null || c == null ||
          !identical(c, controller) || !c.value.isInitialized || c.value.hasError) {
        return null;
      }
      _finished = false;
      _claimed = true;
      _feed = feed;
      feed._loan = this;
      return c;
    }
    if (_claimed) return null;
    _claimed = true;
    return controller;
  }

  void muteForReturn() {
    if (_finished || !controller.value.isInitialized) return;
    controller.setVolume(0);
  }

  void giveBack() {
    if (_finished) return;
    _finished = true;
    final feed = _feed;
    _feed = null;
    if (feed == null || !feed.mounted) {
      releaseVideo(controller);
      return;
    }
    // El reel puede devolverlo mientras se desmonta el árbol.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!identical(feed._loan, this)) return;
      if (!feed.mounted) {
        releaseVideo(controller);
        return;
      }
      feed._receive(this);
    });
    WidgetsBinding.instance.scheduleFrame();
  }
}

/// Video del feed: póster hasta que la tarjeta pasa por pantalla; entonces se reproduce sin sonido.
class FeedAutoVideo extends StatefulWidget {
  const FeedAutoVideo({super.key, required this.media, required this.onTap, this.onDoubleTap, this.onAspect, this.fill = false});

  /// Llena siempre el marco (carruseles).
  final bool fill;
  final ValueChanged<double>? onAspect;
  final Media media;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;

  @override
  State<FeedAutoVideo> createState() => _FeedAutoVideoState();
}

class _FeedAutoVideoState extends State<FeedAutoVideo> {
  VideoPlayerController? _c;
  ScrollPosition? _scroll;
  bool _active = false;
  bool _starting = false;
  double visibility = 0;
  FeedVideoHandoff? _loan;
  VideoPlayerController? _loading;
  Completer<bool>? _loadingDone;
  VideoPlayerController? _releasedLoading;
  FeedVideoHandoff? _loadingHandoff;

  @override
  void initState() {
    super.initState();
    FeedVideoFocus.watch(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (position != _scroll) {
      _scroll?.removeListener(_queueMeasure);
      _scroll = position?..addListener(_queueMeasure);
    }
    final page = Scrollable.maybeOf(context, axis: Axis.horizontal)?.position;
    if (page != _page) {
      _page?.removeListener(_queueMeasure);
      _page = page?..addListener(_queueMeasure);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  ScrollPosition? _page;
  Timer? _measureTimer;

  void _queueMeasure() {
    _measureTimer ??= Timer(const Duration(milliseconds: 60), () {
      _measureTimer = null;
      _measure();
    });
  }

  @override
  void dispose() {
    _scroll?.removeListener(_queueMeasure);
    _page?.removeListener(_queueMeasure);
    _measureTimer?.cancel();
    FeedVideoFocus.forget(this);
    final c = _c;
    _c = null;
    final loan = _loan;
    if (loan != null) {
      loan._feed = null;
      loan._source = null;
      _loan = null;
      // Si Reels ya lo había devuelto, nadie más lo va a liberar.
      if (loan._finished) {
        if (identical(c, _loading)) _releasedLoading = c;
        releaseVideo(c);
      }
    } else {
      if (c != null && identical(c, _loading)) _releasedLoading = c;
      releaseVideo(c);
    }
    super.dispose();
  }

  void _tap() {
    if (_loan != null) return;
    var c = _c;
    Future<bool>? ready;
    if (c == null && _loading != null && _loadingDone != null) {
      c = _loading;
      ready = _loadingDone!.future;
      _c = c;
    }
    FeedVideoHandoff? h;
    if (c != null && (c.value.isInitialized || ready != null) && !c.value.hasError) {
      h = FeedVideoHandoff._(this, c, widget.media.url, ready: ready);
      _loan = h;
      if (ready != null) _loadingHandoff = h;
      FeedVideoHandoff._pending = h;
    }
    try {
      widget.onTap();
    } finally {
      if (h != null && identical(FeedVideoHandoff._pending, h)) {
        FeedVideoHandoff._pending = null;
        h.giveBack();
      }
    }
  }

  void _receive(FeedVideoHandoff h) {
    _loan = null;
    final c = h.controller;
    if (identical(c, _loading) && _loadingDone != null && !_loadingDone!.isCompleted) {
      // El feed termina la carga y decide si reproduce, siempre en silencio.
      _c = c;
      setState(() {});
      return;
    }
    if (c.value.hasError || !c.value.isInitialized) {
      _c = null;
      releaseVideo(c);
    } else {
      _c = c;
      c.setVolume(0);
      if (_active) {
        if (!c.value.isPlaying) c.play();
      } else {
        c.pause();
      }
    }
    setState(() {});
    _measure();
  }

  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final origin = box.localToGlobal(Offset.zero);
    final top = origin.dy;
    final height = box.size.height;
    final size = MediaQuery.sizeOf(context);
    final screen = size.height;
    final visible = (math.min(top + height, screen) - math.max(top, 0.0)).clamp(0.0, height);
    final width = box.size.width;
    final across = (math.min(origin.dx + width, size.width) - math.max(origin.dx, 0.0)).clamp(0.0, width);
    visibility = height <= 0 || width <= 0 ? 0 : (visible / height) * (across / width);
    FeedVideoFocus.sync();
  }

  void setActive(bool active) {
    if (_active == active) return;
    _active = active;
    if (_loan != null) return;
    if (active) {
      _start();
    } else {
      _c?.pause();
      if (mounted) setState(() {});
    }
  }

  Future<void> _start() async {
    if (_loan != null) return;
    final existing = _c;
    if (existing != null && existing.value.isInitialized) {
      await existing.setVolume(0);
      if (!mounted || _loan != null || !_active || _c != existing) return;
      await existing.play();
      if (mounted) setState(() {});
      return;
    }
    if (_starting || widget.media.url.isEmpty) return;
    _starting = true;
    final c = VideoPlayerController.networkUrl(Uri.parse(widget.media.url), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    final done = Completer<bool>();
    _loading = c;
    _loadingDone = done;
    _loadingHandoff = null;
    void finishLoading(bool ok) {
      if (!done.isCompleted) done.complete(ok);
      if (identical(_loading, c)) {
        _loading = null;
        _loadingDone = null;
      }
    }

    try {
      await c.initialize();
      await c.setLooping(true);
      await c.setVolume(0);
      final loan = _loan;
      if (loan != null && identical(loan.controller, c)) {
        // Reels ya está esperando este mismo reproductor.
        finishLoading(true);
        if (mounted) setState(() {});
        return;
      }
      final previous = _loadingHandoff;
      if (!mounted && previous != null && identical(previous.controller, c) && !identical(_releasedLoading, c)) {
        // El feed desapareció mientras Reels tenía el reproductor: Reels se encarga de liberarlo.
        finishLoading(true);
        return;
      }
      if (identical(_releasedLoading, c)) {
        finishLoading(false);
        return;
      }
      if (!mounted || !_active) {
        if (_c == c) _c = null;
        finishLoading(false);
        releaseVideo(c);
        return;
      }
      _c = c;
      finishLoading(true);
      final size = c.value.size;
      if (size.width > 0 && size.height > 0) widget.onAspect?.call(size.width / size.height);
      await c.play();
      if (mounted) setState(() {});
    } catch (_) {
      final loan = _loan;
      final previous = _loadingHandoff;
      if (loan != null && identical(loan.controller, c)) {
        // Reels recibe el fallo y devuelve o libera el reproductor.
        finishLoading(false);
      } else if (!mounted && previous != null && identical(previous.controller, c) && !identical(_releasedLoading, c)) {
        finishLoading(false);
      } else {
        finishLoading(false);
        if (_c == c) _c = null;
        if (!identical(_releasedLoading, c)) releaseVideo(c);
      }
    } finally {
      finishLoading(false);
      _starting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final playing = (_active || _loan != null) && c != null && c.value.isInitialized;
    return GestureDetector(
      onTap: _tap,
      onDoubleTap: widget.onDoubleTap,
      child: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Colors.black),
        if (!playing) VideoPoster(media: widget.media),
        if (playing)
          FittedBox(
            fit: !widget.fill && (c.value.aspectRatio < MediaGallery.minFrame - .02 || c.value.aspectRatio > MediaGallery.maxFrame + .02) ? BoxFit.contain : BoxFit.cover,
            child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)),
          ),
        if (playing)
          const Positioned(
            right: 8,
            bottom: 8,
            child: Icon(CupertinoIcons.speaker_slash_fill, color: Colors.white, size: 16),
          ),
      ]),
    );
  }
}

/// Video que se carga al tocarlo y se reproduce dentro de la tarjeta.
class InlineVideo extends StatefulWidget {
  const InlineVideo({super.key, required this.url, this.aspect = 16 / 9, this.autoplay = false, this.loop = true, this.fill = false});

  final bool fill;
  final String url;
  final double aspect;
  final bool autoplay;
  final bool loop;

  @override
  State<InlineVideo> createState() => _InlineVideoState();
}

class _InlineVideoState extends State<InlineVideo> {
  VideoPlayerController? _c;
  bool _loading = false;
  bool _failed = false;
  bool _muted = false;
  final _progress = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    if (widget.autoplay) _start();
  }

  @override
  void dispose() {
    _c?.removeListener(_tick);
    _progress.dispose();
    _c?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_loading) return;
    setState(() => _loading = true);
    final c = VideoPlayerController.networkUrl(Uri.parse(widget.url), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: false));
    try {
      await c.initialize();
      await c.setLooping(widget.loop);
      if (!mounted) {
        c.dispose();
        return;
      }
      songPlayer.pause();
      c.addListener(_tick);
      await c.play();
      setState(() {
        _c = c;
        _loading = false;
      });
    } catch (_) {
      c.dispose();
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  void _tick() {
    final c = _c;
    if (c == null || !c.value.isInitialized) return;
    final total = c.value.duration.inMilliseconds;
    if (total <= 0) return;
    final next = c.value.position.inMilliseconds / total;
    if ((next - _progress.value).abs() > 0.01) _progress.value = next;
    // Solo reconstruir cuando cambia play/pause (icono central).
    if (mounted && (c.value.isPlaying != (_wasPlaying ?? !c.value.isPlaying))) {
      _wasPlaying = c.value.isPlaying;
      setState(() {});
    }
  }

  bool? _wasPlaying;

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) {
      return GestureDetector(
        onTap: _failed ? null : _start,
        child: Container(
          color: Colors.black,
          alignment: Alignment.center,
          child: _failed
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(CupertinoIcons.exclamationmark_triangle, color: Tx.muted),
                  const SizedBox(height: 6),
                  Text(tr('No se pudo reproducir el video'), style: Tx.body(13, color: Tx.muted)),
                ])
              : _loading
                  ? const CupertinoActivityIndicator(color: Colors.white, radius: 14)
                  : Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withAlpha(36),
                        border: Border.all(color: Colors.white.withAlpha(90)),
                      ),
                      child: const Icon(CupertinoIcons.play_fill, color: Colors.white, size: 28),
                    ),
        ),
      );
    }
    final value = c.value;
    return GestureDetector(
      onTap: () => value.isPlaying ? c.pause() : c.play(),
      child: Container(
        color: Colors.black,
        child: Stack(alignment: Alignment.center, children: [
          if (widget.fill && value.size.width > 0 && value.size.height > 0)
            Positioned.fill(
              child: ClipRect(
                child: FittedBox(fit: BoxFit.cover, child: SizedBox(width: value.size.width, height: value.size.height, child: VideoPlayer(c))),
              ),
            )
          else
            AspectRatio(aspectRatio: value.aspectRatio > 0 ? value.aspectRatio : widget.aspect, child: VideoPlayer(c)),
          if (!value.isPlaying)
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withAlpha(110)),
              child: const Icon(CupertinoIcons.play_fill, color: Colors.white, size: 28),
            ),
          Positioned(
            right: 10,
            bottom: 12,
            child: GestureDetector(
              onTap: () {
                setState(() => _muted = !_muted);
                c.setVolume(_muted ? 0 : 1);
              },
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withAlpha(140)),
                child: Icon(_muted ? CupertinoIcons.speaker_slash_fill : CupertinoIcons.speaker_2_fill, color: Colors.white, size: 16),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ValueListenableBuilder<double>(
              valueListenable: _progress,
              builder: (_, progress, __) => LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0).toDouble(),
                minHeight: 3,
                backgroundColor: Colors.white.withAlpha(40),
                valueColor: AlwaysStoppedAnimation(Tx.accentSoft),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Relleno de las zonas seguras que no cambia al abrir el teclado (SafeArea pierde el inferior y mueve el contenido).
class StableSafeArea extends StatelessWidget {
  const StableSafeArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(padding: MediaQuery.viewPaddingOf(context), child: child);
}

/// Sube [child] (la barra con el comentario) por encima del teclado sin cambiar el tamaño de lo que hay detrás: la
/// foto o el video de la vista previa no se encogen ni se desplazan. Usar con `resizeToAvoidBottomInset: false`.
class KeyboardLift extends StatelessWidget {
  const KeyboardLift({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final lift = (MediaQuery.viewInsetsOf(context).bottom - MediaQuery.viewPaddingOf(context).bottom).clamp(0.0, double.infinity).toDouble();
    return Transform.translate(
      offset: Offset(0, -lift),
      child: ColoredBox(color: lift > 0 ? const Color(0xE6000000) : Colors.transparent, child: child),
    );
  }
}

/// Video ajustado al espacio disponible conservando su proporción (el tamaño ya viene girado en los videos verticales).
class FittedVideo extends StatelessWidget {
  const FittedVideo({super.key, required this.controller});

  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    final size = controller.value.size;
    final w = size.width > 0 ? size.width : 9.0;
    final h = size.height > 0 ? size.height : 16.0;
    return SizedBox.expand(
      child: FittedBox(fit: BoxFit.contain, child: SizedBox(width: w, height: h, child: VideoPlayer(controller))),
    );
  }
}

/// Foto ajustada al espacio disponible que se acerca con pellizco (hasta 5×) o doble toque. Sin ampliar, arrastrarla
/// en vertical con un dedo avisa a [onDrag]/[onDragEnd] (para cerrar el visor deslizando); un segundo dedo o un gesto
/// horizontal lo cancela ([onDragCancel]). [onZoom] avisa al ampliarse o volver. Sin ampliar, la foto no se puede mover.
class ZoomImage extends StatefulWidget {
  const ZoomImage({super.key, required this.image, this.onZoom, this.onDrag, this.onDragEnd, this.onDragCancel, this.onTap});

  final ImageProvider image;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onZoom;
  final ValueChanged<double>? onDrag;
  final ValueChanged<double>? onDragEnd;
  final VoidCallback? onDragCancel;

  @override
  State<ZoomImage> createState() => _ZoomImageState();
}

class _ZoomImageState extends State<ZoomImage> with SingleTickerProviderStateMixin {
  final _t = TransformationController();
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 240))
    ..addListener(() {
      final a = _zoomTo;
      if (a != null) _t.value = a.value;
    });
  Animation<Matrix4>? _zoomTo;
  Offset _tapAt = Offset.zero;
  bool _zoomed = false;
  // Gesto de cerrar: se decide tras 12 px; solo vale vertical, con un dedo y sin ampliar.
  Offset _moved = Offset.zero;
  bool _dragging = false;
  bool _ignore = false;

  @override
  void initState() {
    super.initState();
    _t.addListener(_changed);
  }

  @override
  void dispose() {
    _anim.dispose();
    _t.dispose();
    super.dispose();
  }

  void _changed() {
    final zoomed = _t.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
    widget.onZoom?.call(zoomed);
  }

  void _start(ScaleStartDetails d) {
    _moved = Offset.zero;
    _dragging = false;
    _ignore = _zoomed || d.pointerCount > 1;
  }

  void _update(ScaleUpdateDetails d) {
    if (d.pointerCount > 1 || _zoomed) {
      if (_dragging) widget.onDragCancel?.call();
      _dragging = false;
      _ignore = true;
      return;
    }
    if (_ignore) return;
    if (!_dragging) {
      _moved += d.focalPointDelta;
      if (_moved.distance < 12) return;
      if (_moved.dy.abs() <= _moved.dx.abs()) {
        _ignore = true;
        return;
      }
      _dragging = true;
      widget.onDrag?.call(_moved.dy);
      return;
    }
    widget.onDrag?.call(d.focalPointDelta.dy);
  }

  void _end(ScaleEndDetails d) {
    if (_dragging) widget.onDragEnd?.call(d.velocity.pixelsPerSecond.dy);
    _dragging = false;
    // Un pellizco que no llega a ampliar deja la foto exactamente centrada y a su tamaño.
    if (_t.value.getMaxScaleOnAxis() <= 1.01 && _t.value != Matrix4.identity()) _t.value = Matrix4.identity();
  }

  void _toggle() {
    const scale = 2.5;
    final end =
        _zoomed ? Matrix4.identity() : (Matrix4.diagonal3Values(scale, scale, 1)..setTranslationRaw(-_tapAt.dx * (scale - 1), -_tapAt.dy * (scale - 1), 0));
    _zoomTo = Matrix4Tween(begin: _t.value, end: end).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        onTap: widget.onTap,
        onDoubleTapDown: (d) => _tapAt = d.localPosition,
        onDoubleTap: _toggle,
        child: InteractiveViewer(
          transformationController: _t,
          minScale: 1,
          maxScale: 5,
          panEnabled: _zoomed,
          onInteractionStart: _start,
          onInteractionUpdate: _update,
          onInteractionEnd: _end,
          child: SizedBox(
            width: box.maxWidth,
            height: box.maxHeight,
            child: Image(
              image: widget.image,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              frameBuilder: (context, child, frame, sync) => Stack(alignment: Alignment.center, fit: StackFit.expand, children: [
                child,
                if (frame == null && !sync) const Center(child: CupertinoActivityIndicator(color: Colors.white, radius: 14)),
              ]),
              errorBuilder: (_, __, ___) => const Center(child: Icon(CupertinoIcons.photo, color: Colors.white54, size: 44)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Visor de fotos a pantalla completa: cada foto se ajusta a la pantalla (sin moverse con el teclado), se acerca con
/// pellizco o doble toque y, sin ampliar, se cierra deslizando hacia arriba o abajo.
class MediaViewer extends StatefulWidget {
  const MediaViewer({super.key, required this.media, this.initial = 0, this.allowSave = true}) : file = null;

  /// Foto guardada en el teléfono (por ejemplo, una foto cifrada del chat ya descifrada).
  const MediaViewer.file(File this.file, {super.key})
      : media = const [],
        initial = 0,
        allowSave = false;

  final List<Media> media;
  final int initial;
  final File? file;

  /// false en los grupos privados para quien no es administrador: la foto no sale del grupo.
  final bool allowSave;

  @override
  State<MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<MediaViewer> {
  late final PageController _page = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  double _drag = 0;
  bool _zoomed = false;
  int _pointers = 0;
  bool _saving = false;

  int get _count => widget.file != null ? 1 : widget.media.length;

  bool get _canSave => widget.allowSave && widget.file == null && !widget.media[_index].isVideo;

  ImageProvider _image(int i) {
    final file = widget.file;
    return file != null ? FileImage(file) : CachedNetworkImageProvider(widget.media[i].url);
  }

  void _pointer(int delta) {
    final before = _pointers > 1;
    _pointers = (_pointers + delta).clamp(0, 10);
    if (before != _pointers > 1) setState(() {});
  }

  void _dragEnd(double velocity) {
    if (_drag.abs() > 120 || velocity.abs() > 900) {
      Navigator.pop(context);
    } else if (_drag != 0) {
      setState(() => _drag = 0);
    }
  }

  Future<void> _save() async {
    if (_saving || !_canSave) return;
    final media = widget.media[_index];
    setState(() => _saving = true);
    try {
      await DeviceAccess.saveImage(media.url);
      if (mounted) toast(context, tr('Imagen guardada en Fotos.'));
    } on DeviceException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (_) {
      if (mounted) toast(context, tr('No se pudo guardar la imagen.'), error: true);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final opacity = (1 - (_drag.abs() / 400)).clamp(0.3, 1.0).toDouble();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Tx.immersive,
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: Colors.black.withAlpha((opacity * 255).round()),
        // El cuerpo del Scaffold llega con restricciones flexibles: sin SizedBox.expand el Stack mediría lo que la barra
        // superior y la foto quedaría encogida dentro de esa franja.
        body: SizedBox.expand(child: Stack(children: [
          Positioned.fill(
            child: Listener(
              onPointerDown: (_) => _pointer(1),
              onPointerUp: (_) => _pointer(-1),
              onPointerCancel: (_) => _pointer(-1),
              child: Transform.translate(
                offset: Offset(0, _drag),
                child: PageView.builder(
                  controller: _page,
                  physics: _zoomed || _pointers > 1 ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
                  itemCount: _count,
                  onPageChanged: (i) => setState(() {
                    _index = i;
                    _zoomed = false;
                  }),
                  itemBuilder: (_, i) => filtered(
                    i < widget.media.length ? widget.media[i].filter : null,
                    ZoomImage(
                      image: _image(i),
                      onZoom: (zoomed) => setState(() {
                        _zoomed = zoomed;
                        _drag = 0;
                      }),
                      onDrag: (dy) => setState(() => _drag += dy),
                      onDragEnd: _dragEnd,
                      onDragCancel: () => setState(() => _drag = 0),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                CupertinoButton(
                  padding: const EdgeInsets.all(8),
                  onPressed: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(36)),
                    child: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 20),
                  ),
                ),
                const Spacer(),
                if (_count > 1)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text(tr('{index} de {count}', {'index': _index + 1, 'count': _count}), style: TxDark.body(14, weight: FontWeight.w600, color: Colors.white)),
                  ),
                if (_canSave)
                  CupertinoButton(
                    padding: const EdgeInsets.all(8),
                    onPressed: _saving ? null : _save,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(36)),
                      child: _saving
                          ? const SizedBox(width: 20, height: 20, child: CupertinoActivityIndicator(color: Colors.white))
                          : const Icon(CupertinoIcons.arrow_down_to_line, color: Colors.white, size: 20),
                    ),
                  ),
              ]),
            ),
          ),
        ])),
      ),
      ),
    );
  }
}
