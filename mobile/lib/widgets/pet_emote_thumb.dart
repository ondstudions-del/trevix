import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/pet_emote_assets.dart';
import '../core/theme.dart';
import '../models/pet_emote.dart';

/// Póster del emote: imagen con fondo temático (no emoji). Sin WebView, ideal para rejillas.
/// [backdrop] = solo la escena (sin figura), para poner el visor 3D en vivo encima.
class PetEmotePoster extends StatefulWidget {
  const PetEmotePoster({
    super.key,
    required this.emoteKey,
    this.pack,
    this.seasonal = false,
    this.backdrop = false,
  });

  final String emoteKey;
  final String? pack;
  final bool seasonal;
  final bool backdrop;

  @override
  State<PetEmotePoster> createState() => _PetEmotePosterState();

  /// Degradado de reserva mientras baja la imagen (según paquete).
  static Gradient fallbackGradient(String? pack, bool seasonal) {
    if (seasonal) {
      return const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF7F1D1D), Color(0xFF14532D)],
      );
    }
    return switch (pack) {
      'gobkit-dino' => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF9A3412), Color(0xFFF59E0B)],
        ),
      'gobkit-animal013' => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF064E3B), Color(0xFF10B981)],
        ),
      _ => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1E3A8A), Color(0xFF22D3EE)],
        ),
    };
  }
}

class _PetEmotePosterState extends State<PetEmotePoster> {
  String? _file;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void didUpdateWidget(covariant PetEmotePoster old) {
    super.didUpdateWidget(old);
    if (old.emoteKey != widget.emoteKey || old.backdrop != widget.backdrop) {
      _file = null;
      unawaited(_refresh());
    }
  }

  Future<String?> _local() =>
      widget.backdrop ? PetEmoteAssets.localBackdropPath(widget.emoteKey) : PetEmoteAssets.localThumbPath(widget.emoteKey);

  Future<void> _refresh() async {
    var path = await _local();
    if (path == null) {
      await PetEmoteAssets.ensurePoster(widget.emoteKey);
      path = await _local();
    }
    if (mounted && path != null && path != _file) setState(() => _file = path);
  }

  @override
  Widget build(BuildContext context) {
    final path = _file;
    return DecoratedBox(
      decoration: BoxDecoration(gradient: PetEmotePoster.fallbackGradient(widget.pack, widget.seasonal)),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: path == null
            ? const SizedBox.expand(key: ValueKey('empty'))
            : Image.file(
                File(path),
                key: ValueKey(path),
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
              ),
      ),
    );
  }
}

/// Miniatura cuadrada con esquinas redondeadas (póster del emote).
class PetEmoteThumb extends StatelessWidget {
  const PetEmoteThumb({
    super.key,
    required this.emoteKey,
    this.pack,
    this.thumbUrl,
    this.height = 72,
    this.seasonal = false,
    this.motionId,
    this.animationName,
    this.radius = 14,
  });

  final String emoteKey;
  final String? pack;
  final String? thumbUrl;
  final double height;
  final bool seasonal;
  final String? motionId;
  final String? animationName;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: PetEmotePoster(emoteKey: emoteKey, pack: pack, seasonal: seasonal),
      ),
    );
  }
}

void prefetchPetEmoteModels(Iterable<PetEmoteItem> items) => PetEmoteAssets.schedulePrefetch(items.take(6));

/// Insignia pequeña sobre pósters (Gratis, temporada…).
class PetEmoteBadge extends StatelessWidget {
  const PetEmoteBadge({super.key, required this.label, this.icon, this.color});

  final String label;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Tx.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Tx.alpha(const Color(0xFF000000), .45),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Tx.alpha(c, .7), width: .8),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 10, color: c), const SizedBox(width: 3)],
        Text(label, style: Tx.body(9.5, weight: FontWeight.w700, color: Colors.white)),
      ]),
    );
  }
}

/// Icono de temporada para pósters navideños.
const IconData petEmoteSeasonIcon = CupertinoIcons.snow;
