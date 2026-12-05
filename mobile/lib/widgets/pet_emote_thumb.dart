import 'package:flutter/material.dart';

import '../core/pet_emote_assets.dart';
import '../core/theme.dart';
import '../models/pet_emote.dart';
import 'pet_emote_model_view.dart';

/// Miniatura del emote: modelo 3D animado (GLB local).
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
  });

  final String emoteKey;
  final String? pack;
  final String? thumbUrl;
  final double height;
  final bool seasonal;
  final String? motionId;
  final String? animationName;

  @override
  Widget build(BuildContext context) {
    return PetEmoteModelView(
      emoteKey: emoteKey,
      height: height,
      pack: pack,
      seasonal: seasonal,
      motionId: motionId,
      animationName: animationName,
    );
  }

  static Gradient thumbGradient(String? pack, bool seasonal) {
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