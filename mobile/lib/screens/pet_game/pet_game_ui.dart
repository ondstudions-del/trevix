import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/pet_game.dart';
import '../../core/theme.dart';
import '../../widgets/logo.dart';

import '../../widgets/emoji_text.dart';
/// Nombre visible del minijuego.
const kBattleDragonsName = 'THE BATTLE DRAGONS';

/// Panel oscuro con borde de marca: base de los menús de THE BATTLE DRAGONS.
class GamePanel extends StatelessWidget {
  const GamePanel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF2181820), Color(0xF20B0B0E)],
        ),
        borderRadius: BorderRadius.circular(Tx.radiusXl),
        border: Border.all(color: Tx.alpha(Tx.purple500, .38), width: 1.2),
        boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .32), blurRadius: 30, offset: const Offset(0, 10))],
      ),
      child: child,
    );
  }
}

/// Logotipo del juego: emblema + tipografía estable (un solo ShaderMask, sin letras saltadas).
class GameTitle extends StatelessWidget {
  const GameTitle({super.key, this.size = 34, this.showMark = true});

  final double size;
  final bool showMark;

  @override
  Widget build(BuildContext context) {
    final line = size * .7;
    final base = TxDark.display(line, weight: FontWeight.w800, height: 1.05).copyWith(
      color: Colors.white,
      letterSpacing: 1.2,
    );
    final glow = base.copyWith(shadows: [
      Shadow(color: const Color(0xE009090B), blurRadius: 0, offset: const Offset(0, 1.5)),
      Shadow(color: Tx.alpha(Tx.purple, .65), blurRadius: 16),
      Shadow(color: Tx.alpha(const Color(0xFFF97316), .28), blurRadius: 22, offset: const Offset(0, 4)),
    ]);
    Widget titleBlock(TextStyle style) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('THE BATTLE', textAlign: TextAlign.center, style: style),
            Text('DRAGONS', textAlign: TextAlign.center, style: style),
          ],
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (showMark) ...[
        Container(
          width: size * 1.55,
          height: size * 1.55,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: Tx.brand,
            boxShadow: [
              BoxShadow(color: Tx.alpha(Tx.purple, .55), blurRadius: 22, offset: const Offset(0, 8)),
              BoxShadow(color: Tx.alpha(const Color(0xFFF97316), .28), blurRadius: 18, offset: const Offset(0, 2)),
            ],
            border: Border.all(color: Colors.white.withOpacity(.22), width: 1.5),
          ),
          padding: EdgeInsets.all(size * .12),
          child: ClipOval(
            child: Image.asset('assets/pet_game/battle_dragons_mark.jpg', fit: BoxFit.cover),
          ),
        ),
        SizedBox(height: size * .26),
      ],
      // Sombra fuera del mask + un solo ShaderMask → tipografía alineada sin letras saltadas.
      Stack(alignment: Alignment.center, children: [
        titleBlock(glow.copyWith(color: Colors.transparent)),
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => Tx.brandText.createShader(Offset.zero & bounds.size),
          child: titleBlock(base),
        ),
      ]),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0x8C09090B),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: TxDark.borderStrong),
        ),
        child: Text(tr('Conecta. Vuela. Descubre.'), style: TxDark.body(12, weight: FontWeight.w600, color: Colors.white.withOpacity(.85))),
      ),
    ]);
  }
}

/// Insignia redonda con el número de nivel (anillo con el degradado de marca).
class GameLevelEmblem extends StatelessWidget {
  const GameLevelEmblem({super.key, required this.level, this.size = 64});

  final int level;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: Tx.ring,
        boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .5), blurRadius: 18)],
      ),
      child: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [Color(0xFF2A2140), TxDark.surface1], radius: .9),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(tr('NV'), style: TxDark.body(size * .14, weight: FontWeight.w800, color: TxDark.muted).copyWith(letterSpacing: 1.2, height: 1)),
          GradientText('$level', style: TxDark.display(size * .42, weight: FontWeight.w800, height: 1.05)),
        ]),
      ),
    );
  }
}

/// Barra de experiencia con brillo superior.
class GameXpBar extends StatelessWidget {
  const GameXpBar({super.key, required this.value, this.height = 12});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(height);
    return Container(
      height: height,
      decoration: BoxDecoration(color: const Color(0xFF0A0A0D), borderRadius: r, border: Border.all(color: TxDark.borderStrong)),
      child: ClipRRect(
        borderRadius: r,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: value.clamp(0.03, 1.0),
            child: Container(
              decoration: BoxDecoration(gradient: Tx.brand, borderRadius: r),
              foregroundDecoration: BoxDecoration(
                borderRadius: r,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white.withOpacity(.32), Colors.white.withOpacity(0)],
                  stops: const [0, .55],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nivel del dragón: insignia, nombre, escalera de niveles y barra de puntos.
class GameLevelCard extends StatelessWidget {
  const GameLevelCard({super.key, required this.profile, this.value});

  final PetGameProfile profile;

  /// Progreso a mostrar (para animarlo); por defecto el del perfil.
  final double? value;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final next = p.next;
    final total = p.levels.length;
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      GameLevelEmblem(level: p.level),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(tr(p.levelName), maxLines: 1, style: TxDark.display(17, weight: FontWeight.w800)),
          ),
          const SizedBox(height: 6),
          Row(children: [
            for (var i = 1; i <= total; i++) ...[
              Expanded(
                child: Container(
                  height: 5,
                  decoration: BoxDecoration(
                    gradient: i <= p.level ? Tx.brand : null,
                    color: i <= p.level ? null : TxDark.surface4,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              if (i < total) const SizedBox(width: 4),
            ],
            const SizedBox(width: 8),
            if (next == null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(99)),
                child: TxEmojiText('👑 ${tr('MÁX')}', style: TxDark.body(10, weight: FontWeight.w800)),
              )
            else
              Text('${p.level}/$total', style: TxDark.body(11, weight: FontWeight.w800, color: TxDark.muted)),
          ]),
          const SizedBox(height: 10),
          GameXpBar(value: value ?? p.progress),
          const SizedBox(height: 6),
          Text(
            next == null
                ? tr('¡Nivel máximo! Sigue sumando puntos.')
                : tr('{a} / {b} pts · faltan {c} para {name}', {
                    'a': grouped(p.totalPoints),
                    'b': grouped(next.min),
                    'c': grouped(next.min - p.totalPoints),
                    'name': tr(next.name),
                  }),
            maxLines: 2,
            style: TxDark.body(11.5, color: TxDark.muted, height: 1.3),
          ),
        ]),
      ),
    ]);
  }
}

/// Casilla de estadística con icono en círculo de color.
class GameStatTile extends StatelessWidget {
  const GameStatTile({super.key, required this.icon, required this.value, required this.label, required this.accent});

  final String icon;
  final String value;
  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Tx.alpha(accent, .16), TxDark.surface2],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Tx.alpha(accent, .35)),
        ),
        child: Column(children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Tx.alpha(accent, .2)),
            child: Text(icon, style: const TextStyle(fontSize: 16)),
          ),
          const SizedBox(height: 6),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, maxLines: 1, style: TxDark.display(18, weight: FontWeight.w800))),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label.toUpperCase(), maxLines: 1, style: TxDark.body(9.5, weight: FontWeight.w700, color: TxDark.muted).copyWith(letterSpacing: .6)),
          ),
        ]),
      ),
    );
  }
}

/// Botón principal tipo juego: degradado de marca con canto inferior (efecto 3D), se hunde al tocarlo.
class GamePlayButton extends StatefulWidget {
  const GamePlayButton({super.key, required this.label, required this.onPressed, this.icon = CupertinoIcons.play_fill, this.loading = false, this.pulse = true});

  final String label;
  final VoidCallback? onPressed;
  final IconData icon;
  final bool loading;
  final bool pulse;

  @override
  State<GamePlayButton> createState() => _GamePlayButtonState();
}

class _GamePlayButtonState extends State<GamePlayButton> with SingleTickerProviderStateMixin {
  static const _h = 60.0, _edge = 5.0;
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  bool _down = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.of(context).disableAnimations || !widget.pulse;
    if (still) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.loading;
    final r = BorderRadius.circular(_h / 2.6);
    final face = AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      height: _h,
      margin: EdgeInsets.only(top: _down ? _edge : 0, bottom: _down ? 0 : _edge),
      decoration: BoxDecoration(
        gradient: Tx.brand,
        borderRadius: r,
        border: Border.all(color: Colors.white.withOpacity(.22)),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withOpacity(.24), Colors.white.withOpacity(0)],
          stops: const [0, .5],
        ),
      ),
      child: Center(
        child: widget.loading
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white))
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withOpacity(.2)),
                      child: Icon(widget.icon, size: 17, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Text(widget.label.toUpperCase(), style: TxDark.display(20, weight: FontWeight.w800).copyWith(letterSpacing: 1.4)),
                  ]),
                ),
              ),
      ),
    );
    final button = SizedBox(
      height: _h + _edge,
      child: Stack(children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: _h,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: const LinearGradient(colors: [Tx.purple700, Color(0xFF1D4ED8)]),
              boxShadow: enabled ? [BoxShadow(color: Tx.alpha(Tx.purple, .45), blurRadius: 22, offset: const Offset(0, 8))] : null,
            ),
          ),
        ),
        Positioned.fill(child: face),
      ]),
    );
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1 : .6,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: enabled
            ? (_) {
                setState(() => _down = false);
                widget.onPressed!();
              }
            : null,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (_, child) => Transform.scale(scale: 1 + Curves.easeInOut.transform(_pulse.value) * .02, child: child),
          child: button,
        ),
      ),
    );
  }
}

/// Tres consejos rápidos en el menú y acceso a las instrucciones completas.
class GameQuickTips extends StatelessWidget {
  const GameQuickTips({super.key, required this.onMore, this.compact = false});

  final VoidCallback onMore;

  /// Pantallas bajas: solo la fila con el acceso a la guía.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    Widget tip(String icon, String title, String sub) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
            decoration: BoxDecoration(color: TxDark.surface2, borderRadius: BorderRadius.circular(Tx.radiusMd), border: Border.all(color: TxDark.border)),
            child: Column(children: [
              Text(icon, style: const TextStyle(fontSize: 20)),
              const SizedBox(height: 4),
              FittedBox(fit: BoxFit.scaleDown, child: Text(title, maxLines: 1, style: TxDark.body(12, weight: FontWeight.w800))),
              FittedBox(fit: BoxFit.scaleDown, child: Text(sub, maxLines: 1, style: TxDark.body(10.5, color: TxDark.muted))),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text(tr('CÓMO JUGAR'), style: TxDark.body(11, weight: FontWeight.w800, color: TxDark.muted).copyWith(letterSpacing: 1)),
        const Spacer(),
        GestureDetector(
          onTap: onMore,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(tr('Ver guía'), style: TxDark.body(12, weight: FontWeight.w700, color: Tx.purple400)),
              const Icon(CupertinoIcons.chevron_right, size: 13, color: Tx.purple400),
            ]),
          ),
        ),
      ]),
      if (compact)
        TxEmojiText(tr('👆 Desliza para volar · 🔥 Doble toque: fuego'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TxDark.body(12, color: TxDark.muted))
      else ...[
        const SizedBox(height: 8),
        Row(children: [
          tip('👆', tr('Desliza'), tr('para volar')),
          const SizedBox(width: 8),
          tip('🔥', tr('Doble toque'), tr('lanza fuego')),
          const SizedBox(width: 8),
          tip('🪙', tr('Recoge'), tr('y esquiva')),
        ]),
      ],
    ]);
  }
}

/// Guía completa del juego (se abre sobre el menú).
class GameGuideOverlay extends StatelessWidget {
  const GameGuideOverlay({super.key, required this.onClose, required this.padding});

  final VoidCallback onClose;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    Widget row(String icon, String title, String body, {Widget? extra}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(gradient: Tx.brandSoft, borderRadius: BorderRadius.circular(12), border: Border.all(color: Tx.alpha(Tx.purple500, .3))),
              child: Text(icon, style: const TextStyle(fontSize: 19)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TxDark.body(14, weight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(body, style: TxDark.body(12.5, color: TxDark.muted, height: 1.35)),
                if (extra != null) ...[const SizedBox(height: 8), extra],
              ]),
            ),
          ]),
        );
    Widget chip(String t) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(color: TxDark.surface3, borderRadius: BorderRadius.circular(99), border: Border.all(color: TxDark.borderStrong)),
          child: Text(t, style: TxDark.body(11.5, weight: FontWeight.w700)),
        );
    return Positioned.fill(
      child: GestureDetector(
        onTap: onClose,
        child: Container(
          color: const Color(0xB3000000),
          padding: EdgeInsets.fromLTRB(16, padding.top + 16, 16, padding.bottom + 16),
          alignment: Alignment.center,
          child: GestureDetector(
            onTap: () {},
            child: GamePanel(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                GradientText(tr('Cómo jugar'), align: TextAlign.center, style: TxDark.display(24, weight: FontWeight.w800)),
                const SizedBox(height: 16),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      row('👆', tr('Vuela'), tr('Desliza el dedo por la pantalla para mover a tu dragón en cualquier dirección.')),
                      row('🔥', tr('Lanza fuego'), tr('Toca dos veces la pantalla (o el botón 🔥) para lanzar una bola de fuego. Las cargas se recuperan solas.')),
                      row('🪙', tr('Monedas, gemas y cofres'), tr('Recógelos para sumar puntos. Si juntas muchas monedas seguidas haces combos.')),
                      row('⚡', tr('Poderes'), tr('Atrápalos en el aire para ganar ventaja durante unos segundos.'),
                          extra: Wrap(spacing: 6, runSpacing: 6, children: [
                            chip('🧲 ${tr('Imán')}'),
                            chip('🛡️ ${tr('Escudo')}'),
                            chip('⚡ ${tr('Impulso')}'),
                            chip('×2 ${tr('Multiplicador')}'),
                            chip('💚 ${tr('Energía')}'),
                          ])),
                      row('⚠️', tr('Peligros'), tr('Esquiva rayos, rocas, montañas y criaturas que atacan. Cada golpe te quita un corazón.')),
                      row('🌗', tr('Mundo vivo'), tr('Mientras vuelas el día pasa a la noche y el mundo cambia de estación.')),
                      row('🐉', tr('Niveles'), tr('Tus puntos se acumulan partida tras partida: al subir de nivel tu dragón gana corazones y fuego.')),
                    ]),
                  ),
                ),
                const SizedBox(height: 6),
                GamePlayButton(label: tr('¡Entendido!'), icon: CupertinoIcons.checkmark_alt, pulse: false, onPressed: onClose),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Créditos de OOODAAA STUDIOS.
class GameCopyright extends StatelessWidget {
  const GameCopyright({super.key, this.full = false});

  final bool full;

  @override
  Widget build(BuildContext context) {
    final year = DateTime.now().year;
    return Text(
      full ? '© $year OOODAAA STUDIOS · ${tr('Todos los derechos reservados.')}' : '© $year OOODAAA STUDIOS · $kBattleDragonsName',
      textAlign: TextAlign.center,
      style: TxDark.body(10.5, weight: FontWeight.w600, color: Colors.white.withOpacity(.55)).copyWith(letterSpacing: .3),
    );
  }
}
