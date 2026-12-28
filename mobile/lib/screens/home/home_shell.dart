import 'dart:io';

import 'package:flutter/cupertino.dart';
import '../../widgets/tx_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/appearance.dart';
import '../../core/audio.dart';
import '../../core/background.dart';
import '../../core/deeplinks.dart';
import '../../core/e2ee.dart';
import '../../core/events.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/routes.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/xmas.dart';
import '../../widgets/account_switcher.dart';
import '../../widgets/common.dart';
import '../../widgets/upload_progress.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/live_alert.dart';
import '../explore/explore_screen.dart';
import '../feed/feed_screen.dart';
import '../music/artist_screen.dart';
import '../notifications/notifications_screen.dart';
import '../playlists/playlist_screens.dart';
import '../profile/profile_screen.dart';
import '../auth/follow_onboarding_screen.dart';
import '../settings/permissions_screen.dart';
import '../stories/story_create_screen.dart';
import '../xmas/xmas_tree_screen.dart';
import '../xmas/xmas_widgets.dart';

/// Señal para que una pestaña vuelva arriba al tocarla estando activa.
final tabReselect = ValueNotifier<int>(-1);

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;
  final _visited = <int>{0};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    homeTabRequest.addListener(_onTabRequest);
    XmasApi.season().catchError((_) => const XmasSeason());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final app = context.read<AppState>();
      final uid = app.me?.id;
      if (app.needsFollowOnboarding && mounted) {
        await push(context, const FollowOnboardingScreen(), fullscreen: true);
      }
      if (await shouldShowPermissionsIntro() && mounted) {
        push(context, const PermissionsScreen(onboarding: true), fullscreen: true);
      }
      if (mounted) DeepLinks.instance.attach();
      await BackgroundNotices.start();
      // Con la clave del cifrado cargada (del llavero o de la copia del servidor) los chats abren ya descifrados y
      // las notificaciones muestran el mensaje y se puede responder desde ellas.
      if (uid != null) {
        try {
          await e2ee.load(uid);
        } catch (_) {}
      }
      // Precarga la bandeja en segundo plano para que al abrir la pestaña ya esté lista.
      if (mounted && !_visited.contains(3)) {
        setState(() => _visited.add(3));
      }
    });
  }

  @override
  void dispose() {
    DeepLinks.instance.detach();
    homeTabRequest.removeListener(_onTabRequest);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onTabRequest() {
    final tab = homeTabRequest.value;
    if (tab < 0 || !mounted) return;
    homeTabRequest.value = -1;
    setState(() {
      _tab = tab;
      _visited.add(tab);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final app = context.read<AppState>();
    if (state == AppLifecycleState.resumed) {
      app.resumePolling();
    } else if (state == AppLifecycleState.paused) {
      app.pausePolling();
      songPlayer.pause();
    }
  }

  void _select(int i) {
    HapticFeedback.selectionClick();
    feedChromeHidden.value = false;
    if (i == 2) {
      _create();
      return;
    }
    if (i == _tab) {
      tabReselect.value = -1;
      tabReselect.value = i;
      return;
    }
    // Al cambiar de sección se corta cualquier audio (feed, stories, canciones).
    songPlayer.stop();
    setState(() {
      _tab = i;
      _visited.add(i);
    });
  }

  void _create() {
    final me = context.read<AppState>().me;
    final xmas = XmasApi.cachedSeason;
    XmasApi.season().catchError((_) => const XmasSeason());
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SheetFrame(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 14),
            child: Text(tr('Crear'), style: Tx.display(22)),
          ),
          Row(children: [
            Expanded(
              child: _CreateTile(
                glyph: TxGlyph.compose,
                label: tr('Publicación'),
                colors: const [Tx.purple500, Tx.blue],
                onTap: () {
                  Navigator.pop(ctx);
                  openComposer(context);
                },
              ),
            ),
            const SizedBox(width: 10),
            // Las cuentas de creador de contenido no publican hilos: en su lugar, sus listas de reproducción.
            if (me != null && me.user.isCreator)
              Expanded(
                child: _CreateTile(
                  glyph: TxGlyph.playlist,
                  label: tr('Lista de reproducción'),
                  colors: const [Color(0xFFA855F7), Color(0xFFEC4899)],
                  onTap: () async {
                    Navigator.pop(ctx);
                    final created = await editPlaylist(context);
                    if (created != null && mounted) push(context, PlaylistScreen(playlist: created));
                  },
                ),
              )
            else
              Expanded(
                child: _CreateTile(
                  glyph: TxGlyph.quote,
                  label: tr('Hilo'),
                  colors: const [Color(0xFFA855F7), Color(0xFFEC4899)],
                  onTap: () {
                    Navigator.pop(ctx);
                    openComposer(context, format: 'thread');
                  },
                ),
              ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: _CreateTile(
                glyph: TxGlyph.camera,
                label: tr('Historia'),
                colors: const [Color(0xFFDB2777), Color(0xFFF59E0B)],
                onTap: () {
                  Navigator.pop(ctx);
                  push(context, const StoryCreateScreen(), fullscreen: true);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CreateTile(
                glyph: TxGlyph.reels,
                label: 'Reel',
                colors: const [Color(0xFFF43F5E), Color(0xFF8B5CF6)],
                onTap: () {
                  Navigator.pop(ctx);
                  openReelCamera(context);
                },
              ),
            ),
          ]),
          if (xmas != null && (xmas.isActive || xmas.myTreeId != null)) ...[
            const SizedBox(height: 10),
            _XmasCreateTile(
              hasTree: xmas.myTreeId != null,
              onTap: () {
                Navigator.pop(ctx);
                openXmasTree(context);
              },
            ),
          ],
          // Solo quien ya es artista ve «Subir canción»; el resto llega al Panel de artista desde Música o Ajustes.
          if (me != null && me.user.isMusicArtist) ...[
            const SizedBox(height: 10),
            _CreateTile(
              glyph: TxGlyph.music,
              label: tr('Subir canción'),
              colors: const [Tx.blue, Tx.cyan],
              compact: true,
              onTap: () {
                Navigator.pop(ctx);
                push(context, const ArtistScreen());
              },
            ),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = context.read<AppState>().me!;
    final pages = <Widget>[
      const FeedScreen(),
      _visited.contains(1) ? const ExploreScreen() : const SizedBox.shrink(),
      const SizedBox.shrink(),
      _visited.contains(3) ? const NotificationsScreen() : const SizedBox.shrink(),
      _visited.contains(4) ? ProfileScreen(username: me.username, asTab: true) : const SizedBox.shrink(),
    ];
    // Botón o gesto «atrás» de Android: desde otra pestaña vuelve al inicio antes de salir de la app.
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tab != 0) _select(0);
      },
      child: Scaffold(
        extendBody: true,
        body: LiveAlertHost(
          tab: _tab,
          child: Stack(children: [
            Positioned.fill(child: TxTabStack(index: _tab, children: pages)),
            if (_tab != 0)
              Positioned(
                left: 0,
                right: 0,
                top: MediaQuery.paddingOf(context).top + 52,
                child: Material(
                  type: MaterialType.transparency,
                  child: UploadProgressList(userId: me.user.id),
                ),
              ),
          ]),
        ),
        bottomNavigationBar: ValueListenableBuilder<bool>(
          valueListenable: feedChromeHidden,
          builder: (context, hidden, child) => AnimatedSlide(
            offset: hidden && _tab == 0 ? const Offset(0, 1.3) : Offset.zero,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: child,
          ),
          child: Selector<AppState, int>(
            selector: (_, s) => s.counts.activity,
            builder: (_, activity, __) => _GlassNav(
              index: _tab,
              onTap: _select,
              activity: activity,
              avatar: Avatar(user: me.user, size: 28),
              onProfileLongPress: () => showAccountSwitcher(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassNav extends StatelessWidget {
  const _GlassNav({required this.index, required this.onTap, required this.activity, required this.avatar, this.onProfileLongPress});

  final int index;
  final ValueChanged<int> onTap;

  /// Mantener pulsada la pestaña del perfil abre el cambio de cuenta.
  final VoidCallback? onProfileLongPress;
  final int activity;
  final Widget avatar;

  static const _height = 66.0;
  static const _labels = ['Inicio', 'Explorar', 'Crear', 'Notificaciones', 'Perfil'];

  /// Android con los tres botones (atrás, inicio, recientes): la barra del sistema es alta y no tiene gestos laterales.
  /// Con navegación por gestos Android reserva las zonas de «atrás» a los lados.
  static bool _buttonNavigation(MediaQueryData media) =>
      Platform.isAndroid && media.viewPadding.bottom >= 32 && media.systemGestureInsets.left == 0 && media.systemGestureInsets.right == 0;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottom = media.padding.bottom;
    final docked = _buttonNavigation(media);

    Widget indicator(bool selected) => AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          width: selected ? 18 : 0,
          height: 3,
          margin: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            gradient: Tx.brand,
            borderRadius: BorderRadius.circular(2),
            boxShadow: selected ? [BoxShadow(color: Tx.alpha(Tx.purple500, .8), blurRadius: 8)] : null,
          ),
        );

    Widget slot(int i, Widget child) => Expanded(
          child: Semantics(
            button: true,
            selected: i == index,
            label: i == 3 && activity > 0 ? tr('{label}, {count} sin ver', {'label': tr(_labels[i]), 'count': activity}) : tr(_labels[i]),
            hint: i == 4 && onProfileLongPress != null ? tr('Mantén pulsado para cambiar de cuenta') : null,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(i),
              onLongPress: i == 4 && onProfileLongPress != null
                  ? () {
                      HapticFeedback.mediumImpact();
                      onProfileLongPress!();
                    }
                  : null,
              child: SizedBox(
                height: _height,
                child: Appearance.instance.liquidGlass ? LiquidGlassPress(child: child) : child,
              ),
            ),
          ),
        );

    Widget item(int i, TxGlyph glyph, {int badge = 0}) {
      final selected = i == index;
      return slot(
        i,
        Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const SizedBox(height: 9),
          Stack(clipBehavior: Clip.none, children: [
            AnimatedScale(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              scale: selected ? 1.1 : 1,
              child: selected
                  ? TxIcon(glyph, size: 25, filled: true, gradient: Tx.brandText, stroke: 2)
                  : TxIcon(glyph, size: 25, color: Tx.muted, stroke: 1.9),
            ),
            if (badge > 0) Positioned(right: -11, top: -7, child: CountBadge(badge)),
          ]),
          indicator(selected),
        ]),
      );
    }

    final tabs = Row(children: [
      item(0, TxGlyph.home),
      item(1, TxGlyph.explore),
      slot(
        2,
        Center(
          child: Container(
            width: 52,
            height: 44,
            decoration: BoxDecoration(
              gradient: Tx.brand,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Tx.alpha(Colors.white, .18)),
              boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .55), blurRadius: 18, offset: const Offset(0, 6))],
            ),
            alignment: Alignment.center,
            child: const TxIcon(TxGlyph.plus, size: 24, color: Colors.white, stroke: 2.6),
          ),
        ),
      ),
      item(3, TxGlyph.bell, badge: activity),
      slot(
        4,
        Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const SizedBox(height: 9),
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: index == 4 ? Tx.brand : null,
              color: index == 4 ? null : Tx.alpha(Tx.text, .12),
            ),
            child: avatar,
          ),
          indicator(index == 4),
        ]),
      ),
    ]);
    final liquid = Appearance.instance.liquidGlass;
    final navFill = [Tx.surface2, Tx.surface1];
    final navBorder = Tx.border;
    final reduced = Appearance.motionReduced(context);
    // Una lente transparente se desliza hasta la pestaña seleccionada.
    final liquidTabs = Stack(children: [
      Positioned.fill(
        child: IgnorePointer(child: _NavLens(index: index.clamp(0, 4), reduced: reduced)),
      ),
      tabs,
    ]);

    // Botones de Android: barra pegada al borde que también queda detrás de los botones del sistema, para que no
    // floten sobre el contenido.
    if (docked) {
      const radius = BorderRadius.vertical(top: Radius.circular(24));
      final body = Padding(padding: EdgeInsets.only(bottom: bottom), child: SizedBox(height: _height, child: liquid ? liquidTabs : tabs));
      return RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: liquid ? null : [BoxShadow(color: Colors.black.withAlpha(Tx.isDark ? 120 : 26), blurRadius: 24, offset: const Offset(0, -4))],
          ),
          child: liquid
              ? LiquidGlassPane(borderRadius: radius, sigma: 32, refraction: true, child: body)
              : ClipRRect(
                  borderRadius: radius,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: navFill),
                      border: Border(top: BorderSide(color: navBorder)),
                    ),
                    child: body,
                  ),
                ),
        ),
      );
    }

    // Gestos de Android: la pastilla queda justo encima de la zona del gesto de inicio, sin tapar la barrita.
    final gap = bottom <= 0 ? 12.0 : (Platform.isAndroid ? bottom + 2 : bottom - 10);
    const radius = BorderRadius.all(Radius.circular(28));
    return RepaintBoundary(
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 0, 14, gap),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              if (!liquid) ...[
                BoxShadow(color: Colors.black.withAlpha(Tx.isDark ? 140 : 34), blurRadius: 30, offset: const Offset(0, 12)),
                BoxShadow(color: Tx.alpha(Tx.purple, .16), blurRadius: 40, spreadRadius: -6),
              ],
            ],
          ),
          child: liquid
              ? LiquidGlassPane(
                  borderRadius: radius,
                  sigma: 32,
                  refraction: true,
                  child: SizedBox(height: _height, child: liquidTabs),
                )
              : ClipRRect(
                  borderRadius: radius,
                  child: Container(
                    height: _height,
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: navFill),
                      border: Border.all(color: navBorder),
                    ),
                    child: tabs,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Gota de cristal que viaja entre pestañas estirándose en el camino.
class _NavLens extends StatefulWidget {
  const _NavLens({required this.index, required this.reduced});

  final int index;
  final bool reduced;

  @override
  State<_NavLens> createState() => _NavLensState();
}

class _NavLensState extends State<_NavLens> with SingleTickerProviderStateMixin {
  late final AnimationController _pos = AnimationController.unbounded(vsync: this, value: widget.index.toDouble());
  static const _spring = SpringDescription(mass: 1, stiffness: 240, damping: 19);

  @override
  void didUpdateWidget(covariant _NavLens old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    final target = widget.index.toDouble();
    if (widget.reduced) {
      _pos.value = target;
    } else {
      _pos.animateWith(SpringSimulation(_spring, _pos.value, target, _pos.velocity, tolerance: const Tolerance(distance: .002, velocity: .02)));
    }
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lens = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Tx.alpha(Colors.white, (Tx.isDark ? .16 : .48) * (Appearance.instance.highContrast ? 1 : .6)),
            Tx.alpha(Tx.purple500, Tx.isDark ? .08 : .06),
          ],
        ),
        border: Border.all(color: Tx.alpha(Colors.white, Tx.isDark ? .24 : .7), width: .9),
      ),
    );
    return LayoutBuilder(builder: (context, box) {
      final slot = box.maxWidth / 5;
      final width = (slot - 12).clamp(0.0, double.infinity);
      return AnimatedBuilder(
        animation: _pos,
        child: AnimatedOpacity(
          duration: widget.reduced ? Duration.zero : const Duration(milliseconds: 180),
          opacity: widget.index == 2 ? 0 : 1,
          child: lens,
        ),
        builder: (context, child) {
          final stretch = _pos.isAnimating ? (_pos.velocity.abs() * .06).clamp(0.0, .45) : 0.0;
          final w = width * (1 + stretch);
          final inset = 5 + 5 * stretch;
          final center = slot * (_pos.value + .5);
          return Stack(clipBehavior: Clip.none, children: [
            Positioned(left: center - w / 2, top: inset, bottom: inset, width: w, child: child!),
          ]);
        },
      );
    });
  }
}

/// Acceso a REGALOS DE NAVIDAD en la hoja «Crear»: tarjeta festiva verde pino con nieve y CTA rojo.
class _XmasCreateTile extends StatelessWidget {
  const _XmasCreateTile({required this.hasTree, required this.onTap});

  final bool hasTree;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(20);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: r,
        onTap: onTap,
        child: Ink(
          height: 78,
          decoration: BoxDecoration(gradient: xmasPineGradient, borderRadius: r, border: Border.all(color: Tx.alpha(xmasGold, .5))),
          child: ClipRRect(
            borderRadius: r,
            child: Stack(children: [
              const Positioned.fill(child: XmasSnow(density: .8, opacity: .45)),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: Tx.alpha(Colors.white, .1),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: Tx.alpha(Colors.white, .18)),
                    ),
                    alignment: Alignment.center,
                    child: const XmasTreeMark(size: 38),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('REGALOS DE NAVIDAD', maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.display(14.5, weight: FontWeight.w800, color: xmasGold).copyWith(letterSpacing: .5)),
                      const SizedBox(height: 2),
                      Text(
                        hasTree ? tr('Ver mi árbol y mis regalos') : tr('Crea tu árbol y recibe regalos sorpresa'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Tx.body(12.5, weight: FontWeight.w500, color: Colors.white.withValues(alpha: .85)),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(gradient: xmasRedGradient, shape: BoxShape.circle, border: Border.all(color: Tx.alpha(xmasGold, .7))),
                    child: Icon(hasTree ? CupertinoIcons.chevron_right : CupertinoIcons.plus, size: 16, color: Colors.white),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _CreateTile extends StatelessWidget {
  const _CreateTile({required this.glyph, required this.label, required this.colors, required this.onTap, this.compact = false});

  final TxGlyph glyph;
  final String label;
  final List<Color> colors;
  final VoidCallback onTap;
  /// Fila de ancho completo (icono y texto en línea) en vez de tarjeta.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final icon = Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors),
        borderRadius: BorderRadius.circular(13),
        boxShadow: [BoxShadow(color: colors.first.withAlpha(90), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      alignment: Alignment.center,
      child: TxIcon(glyph, color: Colors.white, size: 22, stroke: 2.1),
    );
    final text = Text(label, style: Tx.body(15, weight: FontWeight.w600));
    final liquid = Appearance.instance.liquidGlass;
    final radius = BorderRadius.circular(20);
    final body = Container(
      height: compact ? 70 : 104,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: radius,
        color: liquid ? Colors.transparent : null,
        border: liquid ? null : Border.all(color: Tx.border),
      ),
      child: compact
          ? Row(children: [icon, const SizedBox(width: 12), Expanded(child: text), Icon(CupertinoIcons.chevron_right, size: 15, color: Tx.subtle)])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [icon, text]),
    );
    final tile = Material(
      color: liquid ? Colors.transparent : Tx.surface3,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: body,
      ),
    );
    if (!liquid) return tile;
    return LiquidGlassPress(compress: true, child: LiquidGlass(borderRadius: radius, sigma: 28, child: tile));
  }
}
