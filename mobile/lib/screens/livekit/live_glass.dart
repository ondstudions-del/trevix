import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Sheet de cristal para flujos LIVE (configuración, OBS).
Future<void> showLiveGlassSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<Widget> children,
  Widget? footer,
  double initialSize = 0.78,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final pad = MediaQuery.paddingOf(ctx);
      return DraggableScrollableSheet(
        initialChildSize: initialSize,
        minChildSize: 0.42,
        maxChildSize: 0.94,
        expand: false,
        builder: (_, scroll) {
          return ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Tx.radiusXl)),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Tx.surface1.withAlpha(246),
                  border: Border(top: BorderSide(color: Tx.borderStrong)),
                ),
                child: ListView(
                  controller: scroll,
                  padding: EdgeInsets.fromLTRB(20, 10, 20, pad.bottom + 16),
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(color: Tx.subtle.withAlpha(100), borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(title, style: Tx.display(20)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 6),
                      Text(subtitle, style: Tx.body(13.5, color: Tx.muted, height: 1.35)),
                    ],
                    const SizedBox(height: 20),
                    ...children,
                    if (footer != null) ...[const SizedBox(height: 8), footer],
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

/// Botón circular sobre vídeo (cerrar, voltear cámara).
class LiveGlassIconButton extends StatelessWidget {
  const LiveGlassIconButton({super.key, required this.icon, required this.onPressed, this.tooltip});

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: Tx.surface2.withAlpha(170),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Tx.text, size: 22),
        ),
      ),
    );
    if (tooltip == null) return btn;
    return Tooltip(message: tooltip!, child: btn);
  }
}

/// CTA «Iniciar LIVE» con degradado de marca TREVIX (no naranja LIVE).
class LiveStartButton extends StatelessWidget {
  const LiveStartButton({super.key, required this.label, this.onPressed, this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return GradientButton(
      label: label,
      onPressed: onPressed,
      loading: loading,
      height: 52,
      icon: CupertinoIcons.dot_radiowaves_left_right,
    );
  }
}