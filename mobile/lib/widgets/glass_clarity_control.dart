import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/appearance.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import 'chat_wallpaper_scenes.dart';
import 'liquid_glass.dart';

/// Control deslizante de la transparencia del liquid glass, con vista previa en vivo.
class GlassClarityControl extends StatefulWidget {
  const GlassClarityControl({super.key});

  @override
  State<GlassClarityControl> createState() => _GlassClarityControlState();
}

class _GlassClarityControlState extends State<GlassClarityControl> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final a = Appearance.instance;
    final value = _dragging ?? a.glassClarity;
    final dark = Tx.isDark;
    final scene = WallpaperScene.all[dark ? 'mesh_iris' : 'silk_rose']!;
    final fill = Tx.alpha(dark ? TxDark.surface1 : Colors.white, .16);
    final percent = (value * 100).round();
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(tr('Transparencia'), style: Tx.body(15.5, weight: FontWeight.w500))),
          Text('$percent %', style: Tx.body(14, color: Tx.onGlassMuted)),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(Tx.radiusLg),
          child: SizedBox(
            height: 128,
            child: Stack(fit: StackFit.expand, children: [
              scene.paint(compact: true),
              Center(
                child: Text('TREVIX', style: Tx.display(44, color: Tx.alpha(dark ? Colors.white : Tx.text, .28))),
              ),
              Center(
                child: LiquidGlassGroup(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    LiquidGlassPane(
                      clarity: value,
                      fill: fill,
                      borderRadius: BorderRadius.circular(22),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(CupertinoIcons.sparkles, size: 17, color: Tx.text),
                        const SizedBox(width: 8),
                        Text(tr('Así se verá'), style: Tx.body(14, weight: FontWeight.w600)),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    LiquidGlassPane(
                      clarity: value,
                      fill: fill,
                      borderRadius: BorderRadius.circular(22),
                      child: SizedBox(width: 44, height: 44, child: Icon(CupertinoIcons.heart_fill, size: 18, color: Tx.text)),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 5,
            activeTrackColor: Tx.accent,
            inactiveTrackColor: Tx.surface4,
            thumbColor: Colors.white,
            overlayColor: Tx.alpha(Tx.accent, .14),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11, elevation: 2),
          ),
          child: Slider(
            value: value,
            semanticFormatterCallback: (v) => '${(v * 100).round()} %',
            onChanged: a.highContrast ? null : (v) => setState(() => _dragging = v),
            onChangeEnd: (v) {
              _dragging = null;
              a.setGlassClarity(v);
            },
          ),
        ),
        Row(children: [
          Text(tr('Esmerilado'), style: Tx.body(12, color: Tx.onGlassMuted)),
          const Spacer(),
          Text(tr('Transparente'), style: Tx.body(12, color: Tx.onGlassMuted)),
        ]),
        if (a.highContrast) ...[
          const SizedBox(height: 8),
          Text(tr('Con el contraste alto activado, el cristal se mantiene opaco.'), style: Tx.body(12.5, color: Tx.onGlassMuted)),
        ] else if ((value - Appearance.defaultGlassClarity).abs() > .01)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => a.setGlassClarity(Appearance.defaultGlassClarity),
              child: Text(tr('Restablecer'), style: Tx.body(13, weight: FontWeight.w600, color: Tx.accent)),
            ),
          ),
      ]),
    );
  }
}
