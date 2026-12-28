import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/twemoji.dart';
import 'emoji_text.dart';

/// Caché propia de emojis: las fotos del feed no expulsan estos PNG pequeños.
class _EmojiImages {
  static const _limit = 240;
  static final Map<String, ui.Image> _images = {};
  static final Map<String, Future<ui.Image?>> _pending = {};

  static ui.Image? peek(String asset) {
    final image = _images.remove(asset);
    if (image == null) return null;
    _images[asset] = image;
    return image.clone();
  }

  static Future<ui.Image?> load(String asset) {
    final cached = peek(asset);
    if (cached != null) return Future<ui.Image?>.value(cached);
    final future = _pending.putIfAbsent(asset, () async {
      try {
        for (var attempt = 0; attempt < 3; attempt++) {
          try {
            final data = await rootBundle.load(asset);
            final codec = await ui.instantiateImageCodec(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            );
            try {
              final frame = await codec.getNextFrame();
              _images[asset] = frame.image;
              while (_images.length > _limit) {
                final first = _images.keys.first;
                _images.remove(first)?.dispose();
              }
              return frame.image;
            } finally {
              codec.dispose();
            }
          } catch (e) {
            if (attempt == 2) {
              debugPrint('TwemojiEmoji $asset: $e');
              return null;
            }
            await Future<void>.delayed(Duration(milliseconds: 150 * (attempt + 1)));
          }
        }
        return null;
      } finally {
        _pending.remove(asset);
      }
    });
    return future.then((_) {
      // El resultado puede haber salido de la caché; en ese caso se vuelve a cargar.
      return peek(asset);
    });
  }
}

/// Glifo de emoji TREVIX empaquetado localmente (carga instantánea, sin red).
class TwemojiEmoji extends StatefulWidget {
  const TwemojiEmoji(this.emoji, {super.key, this.size = 28, this.opacity = 1});

  final String emoji;
  final double size;
  final double opacity;

  @override
  State<TwemojiEmoji> createState() => _TwemojiEmojiState();
}

class _TwemojiEmojiState extends State<TwemojiEmoji> {
  ui.Image? _image;
  String? _asset;
  int _request = 0;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    TwemojiCatalog.ready.addListener(_catalogChanged);
    _resolve();
    if (!TwemojiCatalog.loaded) TwemojiCatalog.ensureLoaded();
  }

  @override
  void didUpdateWidget(covariant TwemojiEmoji oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.emoji != widget.emoji) _resolve();
  }

  void _catalogChanged() {
    if (mounted) _resolve();
  }

  void _resolve() {
    final request = ++_request;
    final asset = TwemojiCatalog.pngAssetForEmoji(widget.emoji);
    _image?.dispose();
    _image = null;
    _asset = asset;
    _failed = false;
    if (asset == null) return;
    final cached = _EmojiImages.peek(asset);
    if (cached != null) {
      _image = cached;
      return;
    }
    _load(asset, request);
  }

  Future<void> _load(String asset, int request) async {
    ui.Image? image;
    for (var i = 0; i < 2 && image == null; i++) {
      image = await _EmojiImages.load(asset);
    }
    if (!mounted || request != _request) {
      image?.dispose();
      return;
    }
    setState(() {
      _image?.dispose();
      _image = image;
      _failed = image == null;
    });
  }

  @override
  void dispose() {
    _request++;
    TwemojiCatalog.ready.removeListener(_catalogChanged);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    Widget child;
    if (_image != null) {
      child = Semantics(
        label: widget.emoji,
        image: true,
        child: RawImage(
          image: _image,
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      );
    } else if (_asset != null && !_failed) {
      child = SizedBox(width: size, height: size);
    } else {
      child = Text(widget.emoji, style: emojiGlyphStyle(fontSize: size), textAlign: TextAlign.center);
    }
    if (widget.opacity >= 1) return child;
    return Opacity(opacity: widget.opacity, child: child);
  }
}
