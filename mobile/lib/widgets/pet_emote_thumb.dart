import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/pet_emote_assets.dart';
import '../core/pet_emote_glyphs.dart';
import '../core/theme.dart';
import '../models/pet_emote.dart';
import 'emoji_text.dart';

/// Miniatura del emote: archivo local o emoji (sin WebView en la rejilla).
class PetEmoteThumb extends StatefulWidget {
  const PetEmoteThumb({
    super.key,
    required this.emoteKey,
    this.pack,
    this.thumbUrl,
    this.height = 72,
    this.seasonal = false,
  });

  final String emoteKey;
  final String? pack;
  final String? thumbUrl;
  final double height;
  final bool seasonal;

  @override
  State<PetEmoteThumb> createState() => _PetEmoteThumbState();
}

class _PetEmoteThumbState extends State<PetEmoteThumb> {
  String? _thumbFile;
  bool _warming = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void didUpdateWidget(covariant PetEmoteThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.emoteKey != widget.emoteKey) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    var local = await PetEmoteAssets.localThumbPath(widget.emoteKey);
    if (local != null && mounted) {
      setState(() => _thumbFile = local);
      return;
    }
    if (!_warming) {
      _warming = true;
      unawaited(PetEmoteAssets.ensureKey(widget.emoteKey).whenComplete(() async {
        _warming = false;
        local = await PetEmoteAssets.localThumbPath(widget.emoteKey);
        if (mounted) setState(() => _thumbFile = local);
      }));
    }
  }

  @override
  Widget build(BuildContext context) {
    final thumb = _thumbFile;
    final bg = _thumbGradient(widget.pack, widget.seasonal);
    return Container(
      height: widget.height,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
      ),
      clipBehavior: Clip.antiAlias,
      child: thumb != null
          ? Image.file(File(thumb), fit: BoxFit.cover, gaplessPlayback: true)
          : Center(
              child: Text(
                petEmoteGlyph(widget.emoteKey),
                style: emojiGlyphStyle(fontSize: widget.height * 0.44),
                textAlign: TextAlign.center,
              ),
            ),
    );
  }

  static Gradient _thumbGradient(String? pack, bool seasonal) {
    if (seasonal) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Tx.alpha(const Color(0xFFB91C1C), .22), Tx.alpha(Tx.purple, .18)],
      );
    }
    return switch (pack) {
      'gobkit-dino' => LinearGradient(
          colors: [Tx.alpha(const Color(0xFF065F46), .25), Tx.alpha(Tx.surface4, .9)],
        ),
      'gobkit-animal013' => LinearGradient(
          colors: [Tx.alpha(Tx.cyan, .2), Tx.alpha(Tx.surface4, .9)],
        ),
      _ => Tx.brandSoft,
    };
  }
}

void prefetchPetEmoteModels(Iterable<PetEmoteItem> items) => PetEmoteAssets.schedulePrefetch(items);