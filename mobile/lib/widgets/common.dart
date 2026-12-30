import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'tx_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation, Tolerance;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../core/api.dart';
import '../core/appearance.dart';
import '../core/haptics.dart';
import '../core/i18n.dart';
import '../core/perf.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../core/twemoji.dart';
import 'emoji_text.dart';
import 'logo.dart';
import 'chat_glass.dart';
import 'liquid_glass.dart';
import 'twemoji_emoji.dart';
import 'tx_icon.dart';

export 'tx_icon.dart';

bool _isGifUrl(String? url) {
  if (url == null || url.isEmpty) return false;
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  return path.endsWith('.gif') || path.contains('.gif?') || path.contains('.gif&');
}

/// Imagen de red con caché, marcador animado y error discreto.
/// Los GIF no usan memCacheWidth/Height: eso congela la animación en el primer fotograma.
class NetImage extends StatelessWidget {
  const NetImage(this.url, {super.key, this.fit = BoxFit.cover, this.width, this.height, this.radius = 0});

  final String? url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final double radius;

  /// Mismo proveedor que usa un NetImage sin medidas, para precargar o medir sin decodificar dos veces.
  static ImageProvider? providerFor(BuildContext context, String? url) {
    if (url == null || !url.startsWith('http') || _isGifUrl(url)) return null;
    final memW = memCachePixels(MediaQuery.sizeOf(context).width, MediaQuery.devicePixelRatioOf(context));
    return ResizeImage.resizeIfNeeded(memW, null, CachedNetworkImageProvider(url));
  }

  @override
  Widget build(BuildContext context) {
    final u = url;
    Widget child;
    if (u == null || u.isEmpty) {
      child = Container(width: width, height: height, color: Tx.surface3);
    } else if (_isLocalMediaUrl(u)) {
      final path = u.startsWith('file:') ? Uri.parse(u).toFilePath(windows: Platform.isWindows) : u;
      child = Image.file(
        File(path),
        fit: fit,
        width: width,
        height: height,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => Container(
          width: width,
          height: height,
          color: Tx.surface3,
          alignment: Alignment.center,
          child: Icon(CupertinoIcons.photo, color: Tx.subtle),
        ),
      );
    } else if (_isGifUrl(u)) {
      // Descarga con caché en disco + deduplicación + reintento; Image.file anima siempre sin congelar el primer fotograma.
      child = _CachedGifImage(url: u, fit: fit, width: width, height: height);
    } else {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      var memW = memCachePixels(width, dpr);
      final memH = memCachePixels(height, dpr);
      if (memW == null && memH == null) {
        memW = memCachePixels(MediaQuery.sizeOf(context).width, dpr);
      }
      child = CachedNetworkImage(
        imageUrl: u,
        fit: fit,
        width: width,
        height: height,
        memCacheWidth: memW,
        memCacheHeight: memH,
        filterQuality: FilterQuality.medium,
        fadeInDuration: const Duration(milliseconds: 140),
        fadeOutDuration: Duration.zero,
        placeholder: (_, __) => Container(width: width, height: height, color: Tx.surface3),
        errorWidget: (_, __, ___) => Container(
          width: width,
          height: height,
          color: Tx.surface3,
          alignment: Alignment.center,
          child: Icon(CupertinoIcons.photo, color: Tx.subtle),
        ),
      );
    }
    return radius > 0 ? ClipRRect(borderRadius: BorderRadius.circular(radius), child: child) : child;
  }
}

bool _isLocalMediaUrl(String u) {
  if (u.startsWith('file:') || u.startsWith('/')) return true;
  // Rutas Windows absolutas (C:\… o \\server\…).
  if (u.length > 2 && u[1] == ':' && (u[2] == '\\' || u[2] == '/')) return true;
  return false;
}

/// Caché en memoria de archivos GIF ya resueltos en disco para pintarlos al instante al hacer scroll o reconstruir.
final Map<String, File> _gifFileCache = <String, File>{};
final Map<String, Future<File?>> _gifInflight = <String, Future<File?>>{};

Future<File?> _loadGifFile(String url) {
  final cached = _gifFileCache[url];
  if (cached != null && cached.existsSync() && cached.lengthSync() > 0) {
    return Future<File?>.value(cached);
  }
  return _gifInflight.putIfAbsent(url, () async {
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          final file = await DefaultCacheManager().getSingleFile(url);
          if (await file.exists() && await file.length() > 0) {
            if (_gifFileCache.length > 120) _gifFileCache.remove(_gifFileCache.keys.first);
            _gifFileCache[url] = file;
            return file;
          }
          await DefaultCacheManager().removeFile(url);
        } catch (_) {
          if (attempt == 0) {
            await DefaultCacheManager().removeFile(url).catchError((_) {});
          }
        }
        if (attempt < 2) {
          await Future<void>.delayed(Duration(milliseconds: attempt == 0 ? 500 : 1200));
        }
      }
      return null;
    } finally {
      _gifInflight.remove(url);
    }
  });
}

class _CachedGifImage extends StatefulWidget {
  const _CachedGifImage({required this.url, required this.fit, this.width, this.height});

  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;

  @override
  State<_CachedGifImage> createState() => _CachedGifImageState();
}

class _CachedGifImageState extends State<_CachedGifImage> {
  File? _file;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(covariant _CachedGifImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _init();
  }

  void _init() {
    final hit = _gifFileCache[widget.url];
    if (hit != null && hit.existsSync() && hit.lengthSync() > 0) {
      _file = hit;
      _failed = false;
      return;
    }
    _file = null;
    _failed = false;
    final url = widget.url;
    _loadGifFile(url).then((file) {
      if (!mounted || widget.url != url) return;
      setState(() {
        _file = file;
        _failed = file == null;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    if (file != null) {
      return Image.file(
        file,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) {
          _gifFileCache.remove(widget.url);
          DefaultCacheManager().removeFile(widget.url).catchError((_) {});
          return Container(
            width: widget.width,
            height: widget.height,
            color: Tx.surface3,
            alignment: Alignment.center,
            child: Icon(CupertinoIcons.photo, color: Tx.subtle),
          );
        },
      );
    }
    if (_failed) {
      return GestureDetector(
        onTap: () {
          setState(() => _failed = false);
          _init();
        },
        child: Container(
          width: widget.width,
          height: widget.height,
          color: Tx.surface3,
          alignment: Alignment.center,
          child: Icon(CupertinoIcons.refresh, color: Tx.subtle, size: 18),
        ),
      );
    }
    return Container(width: widget.width, height: widget.height, color: Tx.surface3);
  }
}

/// Foto de perfil con iniciales de respaldo y, opcionalmente, el anillo de historias o LIVE.
class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    required this.user,
    this.size = 44,
    this.ring = false,
    this.ringSeen = false,
    this.liveRing = false,
    this.online = false,
    this.onTap,
  });

  final User user;
  final double size;
  final bool ring;
  final bool ringSeen;
  /// Anillo rojo de emisión en vivo (prioridad sobre el de historias).
  final bool liveRing;
  final bool online;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final trimmed = user.displayName.trim();
    final initials = trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase();
    final emojiInitial = emojiRun.hasMatch(initials) && emojiRun.matchAsPrefix(initials)?.end == initials.length;
    final inner = ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: isIxAccount(user.username)
            ? IxLogo(size: size, circular: true)
            : user.avatarUrl != null
            ? NetImage(user.avatarUrl, width: size, height: size)
            : DecoratedBox(
                decoration: BoxDecoration(gradient: Tx.brand),
                child: Center(
                  child: emojiInitial
                      ? ListenableBuilder(
                          listenable: TwemojiCatalog.ready,
                          builder: (_, __) => TwemojiEmoji(initials, size: size * .52),
                        )
                      : Text(initials, style: Tx.display(size * .4, color: Colors.white)),
                ),
              ),
      ),
    );
    Widget result = inner;
    if (liveRing || ring) {
      final gap = size > 60 ? 3.5 : 2.5;
      final Gradient? gradient = liveRing
          ? const LinearGradient(colors: [Color(0xFFE11D48), Color(0xFFF97316), Color(0xFFE11D48)])
          : (ringSeen ? null : Tx.ring);
      result = Container(
        padding: EdgeInsets.all(gap),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: gradient,
          color: (!liveRing && ringSeen) ? Tx.surface4 : null,
        ),
        child: Container(
          padding: EdgeInsets.all(gap * .8),
          decoration: BoxDecoration(shape: BoxShape.circle, color: Tx.bg),
          child: inner,
        ),
      );
    }
    if (online) {
      final dot = (size * .26).clamp(9.0, 16.0);
      result = Stack(clipBehavior: Clip.none, children: [
        result,
        Positioned(
          right: ring ? 4 : 0,
          bottom: ring ? 4 : 0,
          child: Container(
            width: dot,
            height: dot,
            decoration: BoxDecoration(color: Tx.success, shape: BoxShape.circle, border: Border.all(color: Tx.bg, width: 2)),
          ),
        ),
      ]);
    }
    if (onTap != null) {
      result = GestureDetector(onTap: onTap, behavior: HitTestBehavior.opaque, child: result);
    }
    return result;
  }
}

/// Nombre con la insignia de verificación.
class NameLine extends StatelessWidget {
  const NameLine({super.key, required this.user, this.size = 15, this.weight = FontWeight.w600, this.showUsername = false, this.maxWidth});

  final User user;
  final double size;
  final FontWeight weight;
  final bool showUsername;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: EmojiText(user.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(size, weight: weight))),
      if (user.isVerified) ...[
        const SizedBox(width: 4),
        VerifiedBadge(size: size * .95),
      ],
      if (isIxAccount(user.username)) ...[
        const SizedBox(width: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(gradient: Tx.brandSoft, borderRadius: BorderRadius.circular(6)),
          child: Text(tr('IA oficial'), style: Tx.body(size - 4, weight: FontWeight.w800, color: Tx.accent)),
        ),
      ],
      if (showUsername) ...[
        const SizedBox(width: 6),
        Flexible(
          child: Text('@${user.username}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(size - 1, color: Tx.subtle)),
        ),
      ],
    ]);
  }
}

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 15});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (b) => Tx.brand.createShader(Offset.zero & b.size),
      child: Icon(CupertinoIcons.checkmark_seal_fill, size: size),
    );
  }
}

/// Insignia del rol en un grupo: creador y administrador con el degradado de la marca, moderador en azul suave.
class GroupRoleBadge extends StatelessWidget {
  const GroupRoleBadge({super.key, required this.role, this.compact = false});

  final String role;

  /// Solo el icono con una etiqueta corta («Admin», «Mod»), para los nombres en las burbujas.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (role != 'owner' && role != 'admin' && role != 'moderator') return const SizedBox.shrink();
    final mod = role == 'moderator';
    final label = compact
        ? switch (role) { 'owner' => tr('Creador'), 'admin' => tr('Admin'), _ => tr('Mod') }
        : groupRoleLabel(role);
    final icon = switch (role) {
      'owner' => CupertinoIcons.star_circle_fill,
      'admin' => CupertinoIcons.shield_lefthalf_fill,
      _ => CupertinoIcons.hammer_fill,
    };
    final fs = compact ? 10.0 : 11.5;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 1.5 : 3),
      decoration: BoxDecoration(
        gradient: mod ? null : Tx.brand,
        color: mod ? Tx.alpha(Tx.blue, .16) : null,
        borderRadius: BorderRadius.circular(compact ? 7 : 9),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: fs + 1, color: mod ? Tx.blue400 : Colors.white),
        const SizedBox(width: 3),
        Text(label, style: Tx.body(fs, weight: FontWeight.w700, color: mod ? Tx.blue400 : Colors.white)),
      ]),
    );
  }
}

/// Botón principal con el degradado de la marca.
class GradientButton extends StatelessWidget {
  const GradientButton({super.key, required this.label, this.onPressed, this.loading = false, this.icon, this.height = 52, this.expand = true});

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final double height;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final radius = BorderRadius.circular(height / 2.6);
    final liquid = Appearance.instance.liquidGlass;
    return LiquidGlassPress(
      compress: true,
      enabled: enabled,
      child: AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1 : .55,
      child: Container(
        height: height,
        width: expand ? double.infinity : null,
        decoration: BoxDecoration(
          gradient: Tx.brand,
          borderRadius: radius,
          border: liquid ? Border.all(color: Tx.alpha(Colors.white, .5), width: 0.8) : null,
          boxShadow: enabled ? [BoxShadow(color: Tx.alpha(Tx.purple, .38), blurRadius: 22, offset: const Offset(0, 8))] : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: enabled
                ? () {
                    TxHaptic.tap();
                    onPressed!();
                  }
                : null,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: expand ? 0 : 22),
              child: Center(
                child: loading
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        if (icon != null) ...[Icon(icon, size: 19, color: Colors.white), const SizedBox(width: 8)],
                        Text(label, style: Tx.body(16, weight: FontWeight.w600, color: Colors.white)),
                      ]),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Botón secundario (superficie con borde).
class SoftButton extends StatelessWidget {
  const SoftButton({super.key, required this.label, this.onPressed, this.icon, this.height = 40, this.color, this.loading = false, this.expand = false});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final Color? color;
  final bool loading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final scoped = !Tx.isDark && TxDark.isScoped(context);
    final fg = color ?? (scoped ? TxDark.text : Tx.text);
    final liquid = Appearance.instance.liquidGlass;
    final radius = BorderRadius.circular(height / 2.6);
    final button = SizedBox(
      height: height,
      width: expand ? double.infinity : null,
      child: Material(
        color: liquid ? Colors.transparent : (scoped ? TxDark.surface3 : Tx.surface3),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: liquid ? BorderSide.none : BorderSide(color: Tx.borderStrong),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: loading || onPressed == null
              ? null
              : () {
                  TxHaptic.tap();
                  onPressed!();
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (loading)
                SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
              else if (icon != null)
                Icon(icon, size: 17, color: fg),
              if (loading || icon != null) const SizedBox(width: 7),
              Text(label, style: Tx.body(14, weight: FontWeight.w600, color: fg)),
            ]),
          ),
        ),
      ),
    );
    return LiquidGlassPress(
      compress: !liquid || expand,
      enabled: !loading && onPressed != null,
      child: liquid
          ? LiquidGlass(
              borderRadius: radius,
              // En listas largas basta el desenfoque; fuera de ellas, la lente completa.
              refraction: Scrollable.maybeOf(context) == null,
              fill: scoped ? Colors.black.withAlpha(90) : null,
              child: button,
            )
          : button,
    );
  }
}

/// Botón redondo de icono con contador opcional.
class IconBadgeButton extends StatelessWidget {
  const IconBadgeButton({super.key, this.icon, this.glyph, this.count = 0, this.onTap, this.size = 24, this.liquidGlass = false})
      : assert(icon != null || glyph != null);

  final IconData? icon;
  final TxGlyph? glyph;
  final int count;
  final VoidCallback? onTap;
  final double size;
  final bool liquidGlass;

  @override
  Widget build(BuildContext context) {
    final liquid = Appearance.instance.liquidGlass;
    final button = GestureDetector(
      onTap: onTap == null
          ? null
          : () {
              TxHaptic.tap();
              onTap!();
            },
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 40,
        height: 40,
        margin: liquid ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: liquid ? Colors.transparent : Tx.alpha(TxDark.isScoped(context) ? Colors.white : Tx.text, .06),
          shape: BoxShape.circle,
          border: liquid ? null : Border.all(color: TxDark.isScoped(context) ? Colors.white24 : Tx.border),
        ),
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          if (glyph != null)
            TxIcon(glyph!, size: size * .88, stroke: 2, color: TxDark.isScoped(context) ? TxDark.text : null)
          else
            Icon(icon, size: size * .9, color: TxDark.isScoped(context) ? TxDark.text : Tx.text),
          if (count > 0 && !liquid) Positioned(right: -5, top: -5, child: CountBadge(count)),
        ]),
      ),
    );
    if (!liquid) return LiquidGlassPress(compress: true, enabled: onTap != null, child: button);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: LiquidGlassPress(
        enabled: onTap != null,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            LiquidGlass(
              refraction: liquidGlass,
              borderRadius: BorderRadius.circular(20),
              sigma: 5,
              fill: TxDark.isScoped(context)
                  ? Colors.black.withAlpha(90)
                  : (liquidGlass ? Tx.alpha(Tx.isDark ? TxDark.surface1 : Colors.white, .14) : null),
              child: button,
            ),
            // El contador queda fuera del recorte circular para no cortarse.
            if (count > 0)
              Positioned(
                right: -2,
                top: -2,
                child: IgnorePointer(child: CountBadge(count)),
              ),
          ],
        ),
      ),
    );
  }
}

class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 18),
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Tx.danger, Color(0xFFEC4899)]),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: Tx.bg, width: 1.5),
      ),
      alignment: Alignment.center,
      child: TxCounter(count > 99 ? '99+' : '$count', style: Tx.body(10, weight: FontWeight.w700, color: Colors.white, height: 1)),
    );
  }
}

/// Chip seleccionable (pestañas, filtros, géneros).
class PillChip extends StatelessWidget {
  const PillChip({super.key, required this.label, required this.selected, required this.onTap, this.icon});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final liquid = !selected && Appearance.instance.liquidGlass;
    final ink = selected
        ? Colors.white
        : (TxDark.isScoped(context) ? Colors.white70 : (liquid ? Tx.onGlassMuted : Tx.muted));
    final chip = GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          gradient: selected ? Tx.brand : null,
          color: selected || liquid ? null : (TxDark.isScoped(context) ? TxDark.surface3 : Tx.surface3),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected || liquid ? Colors.transparent : (TxDark.isScoped(context) ? Colors.white24 : Tx.border)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 15, color: ink), const SizedBox(width: 6)],
          Text(label, style: Tx.body(13.5, weight: FontWeight.w600, color: ink)),
        ]),
      ),
    );
    return LiquidGlassPress(
      compress: !Appearance.instance.liquidGlass,
      child: liquid
          ? LiquidGlass(borderRadius: BorderRadius.circular(20), fill: TxDark.isScoped(context) ? Colors.black.withAlpha(90) : null, child: chip)
          : chip,
    );
  }
}

/// Tarjeta de superficie redondeada.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.margin, this.onTap, this.gradient = false});

  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets? margin;
  final VoidCallback? onTap;
  final bool gradient;

  @override
  Widget build(BuildContext context) {
    final liquid = Appearance.instance.liquidGlass && !gradient;
    final panel = Container(
      margin: liquid ? null : margin,
      decoration: BoxDecoration(
        color: gradient ? null : (liquid ? Colors.transparent : Tx.surface2),
        gradient: gradient ? Tx.brandSoft : null,
        borderRadius: BorderRadius.circular(Tx.radiusLg),
        border: liquid ? null : Border.all(color: gradient ? Tx.alpha(Tx.purple500, .3) : Tx.border),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(Tx.radiusLg),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    if (!liquid) return panel;
    final glass = LiquidGlass(borderRadius: BorderRadius.circular(Tx.radiusLg), child: panel);
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: onTap == null ? glass : LiquidGlassPress(compress: true, child: glass),
    );
  }
}

/// Barra superior de vidrio para las pantallas internas.
class GlassBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassBar({super.key, this.title, this.titleWidget, this.actions = const [], this.leading, this.bottom, this.showBack = true, this.transparent = false, this.liquid = false, this.liquidTitle = false, this.liquidTint});

  final Color? liquidTint;

  final bool transparent;

  /// Barra transparente con controles de vidrio líquido (chats y conversaciones).
  final bool liquid;
  final bool liquidTitle;

  final String? title;
  final Widget? titleWidget;
  final List<Widget> actions;
  final Widget? leading;
  final PreferredSizeWidget? bottom;
  final bool showBack;

  @override
  Size get preferredSize => Size.fromHeight(52 + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final canPop = showBack && Navigator.of(context).canPop();
    final liquid = this.liquid && Appearance.instance.liquidGlass;
    final bar = SafeArea(
      bottom: false,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          height: 52,
          child: Row(children: [
            if (leading != null)
              leading!
            else if (canPop && liquid)
              Padding(
                padding: const EdgeInsets.only(left: 10, right: 8),
                child: LiquidGlassAppear(
                  child: LiquidGlassPress(
                  child: ChatGlass(
                    tint: liquidTint,
                    radius: 20,
                    refraction: true,
                    child: SizedBox.square(
                      dimension: 40,
                      child: CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: () => Navigator.of(context).maybePop(),
                        child: const TxIcon(TxGlyph.back, size: 24, stroke: 2.2),
                      ),
                    ),
                  ),
                  ),
                ),
              )
            else if (canPop)
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                onPressed: () => Navigator.of(context).maybePop(),
                child: const TxIcon(TxGlyph.back, size: 26, stroke: 2.2),
              )
            else
              const SizedBox(width: 16),
            Expanded(
              child: liquid && liquidTitle
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChatGlass(
                    tint: liquidTint,
                          radius: 23,
                          refraction: true,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          child: titleWidget ??
                              EmojiText(title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.display(18, weight: FontWeight.w600)),
                        ),
                      ),
                    )
                  : titleWidget ??
                      EmojiText(title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.display(18, weight: FontWeight.w600)),
            ),
            if (liquid)
              for (final action in actions)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: action is IconButton
                      ? LiquidGlassAppear(delay: 60, child: LiquidGlassPress(
                          child: ChatGlass(
                    tint: liquidTint,
                            radius: 20,
                            refraction: true,
                            child: SizedBox.square(
                              dimension: 40,
                              child: IconButton(
                                onPressed: action.onPressed,
                                tooltip: action.tooltip,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                                icon: action.icon,
                              ),
                            ),
                          ),
                        ))
                      : LiquidGlassAppear(
                          delay: 60,
                          child: LiquidGlassPress(child: ChatGlass(radius: 20, refraction: true, tint: liquidTint, child: action)),
                        ),
                )
            else
              ...actions,
            const SizedBox(width: 6),
          ]),
        ),
        if (bottom != null) bottom!,
      ]),
    );
    if (liquid) {
      // Un degradado suave detrás del encabezado flotante separa los controles del contenido.
      final haze = TxDark.isScoped(context) ? Colors.black : Tx.bg;
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Tx.alpha(haze, .62), Tx.alpha(haze, .22), Tx.alpha(haze, 0)],
            stops: const [0, .65, 1],
          ),
        ),
        child: LiquidGlassGroup(child: bar),
      );
    }
    if (transparent) return bar;
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Tx.bg,
          border: Appearance.instance.liquidGlass ? null : Border(bottom: BorderSide(color: Tx.border)),
        ),
        child: bar,
      ),
    );
  }
}

class Loading extends StatelessWidget {
  const Loading({super.key, this.padding = 40});

  final double padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(padding),
      child: Center(child: CupertinoActivityIndicator(radius: 13, color: Tx.accentSoft)),
    );
  }
}

/// Estado vacío con icono en degradado.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, this.icon, this.glyph, required this.title, this.message, this.action})
      : assert(icon != null || glyph != null);

  final IconData? icon;
  final TxGlyph? glyph;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            gradient: Tx.brandSoft,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: Tx.alpha(Tx.purple500, .35)),
            boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .25), blurRadius: 30, offset: const Offset(0, 10))],
          ),
          alignment: Alignment.center,
          child: glyph != null
              ? TxIcon(glyph!, size: 36, gradient: Tx.brandText, stroke: 1.7)
              : ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (b) => Tx.brandText.createShader(Offset.zero & b.size),
                  child: Icon(icon, size: 34),
                ),
        ),
        const SizedBox(height: 18),
        Text(title, textAlign: TextAlign.center, style: Tx.display(19)),
        if (message != null) ...[
          const SizedBox(height: 8),
          Text(message!, textAlign: TextAlign.center, style: Tx.body(14.5, color: Tx.muted, height: 1.45)),
        ],
        if (action != null) ...[const SizedBox(height: 20), action!],
      ]),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (error is ApiException && (error as ApiException).status == 404) {
      return const NotFoundState();
    }
    return EmptyState(
      icon: CupertinoIcons.wifi_exclamationmark,
      title: tr('No se pudo cargar'),
      message: errorText(error),
      action: SoftButton(label: tr('Reintentar'), icon: CupertinoIcons.refresh, onPressed: onRetry),
    );
  }
}

/// Contenido que ya no existe (404): publicación, perfil, chat…
class NotFoundState extends StatelessWidget {
  const NotFoundState({super.key, this.title, this.message, this.onBack});

  final String? title;
  final String? message;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              gradient: Tx.brandSoft,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Tx.borderStrong),
            ),
            child: Center(
              child: ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (b) => Tx.brandText.createShader(Offset.zero & b.size),
                child: Text('404', style: Tx.display(28, weight: FontWeight.w700)),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(title ?? tr('No encontrado'), textAlign: TextAlign.center, style: Tx.display(20)),
          const SizedBox(height: 8),
          Text(
            message ?? tr('Este contenido ya no está disponible o el enlace no es válido.'),
            textAlign: TextAlign.center,
            style: Tx.body(14.5, color: Tx.muted, height: 1.45),
          ),
          const SizedBox(height: 22),
          SoftButton(
            label: tr('Volver'),
            icon: CupertinoIcons.arrow_left,
            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
          ),
        ]),
      ),
    );
  }
}

/// Interruptor con los colores de la marca. Se toca o se arrastra.
class TxSwitch extends StatefulWidget {
  const TxSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<TxSwitch> createState() => _TxSwitchState();
}

class _TxSwitchState extends State<TxSwitch> with TickerProviderStateMixin {
  static const _width = 52.0, _height = 32.0, _pad = 3.0, _knob = 26.0;

  late final AnimationController _pos = AnimationController.unbounded(vsync: this, value: widget.value ? 1 : 0);
  late final AnimationController _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 140), reverseDuration: const Duration(milliseconds: 200));
  late final CurvedAnimation _squash = CurvedAnimation(parent: _press, curve: Curves.easeOutCubic);
  late final Listenable _anim = Listenable.merge([_pos, _squash]);
  int? _pointer;
  bool _drag = false;

  bool get _enabled => widget.onChanged != null;
  double get _target => widget.value ? 1 : 0;

  @override
  void didUpdateWidget(covariant TxSwitch old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !_drag) _settle();
  }

  @override
  void dispose() {
    _squash.dispose();
    _pos.dispose();
    _press.dispose();
    super.dispose();
  }

  double? _heading;

  static const _spring = SpringDescription(mass: 1, stiffness: 320, damping: 19);

  void _settle() {
    if (!mounted) return;
    final to = _target;
    if (_heading == to && _pos.isAnimating) return;
    _heading = to;
    if (Appearance.motionReduced(context) || ((_pos.value - to).abs() < .001 && !_pos.isAnimating)) {
      _pos.value = to;
      return;
    }
    _pos.animateWith(SpringSimulation(_spring, _pos.value, to, _pos.velocity, tolerance: const Tolerance(distance: .002, velocity: .02)))
        .then((_) {
      if (mounted && !_drag && _heading == to) _pos.value = to;
    });
  }

  void _commit(bool next) {
    if (!_enabled) return _settle();
    if (next != widget.value) {
      TxHaptic.light();
      widget.onChanged!(next);
    }
    // Si la pantalla no acepta el cambio, la perilla vuelve a su sitio.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_drag) _settle();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _down(PointerDownEvent e) {
    if (!_enabled || _pointer != null) return;
    _pointer = e.pointer;
    if (!Appearance.motionReduced(context)) _press.forward();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _press.reverse();
  }

  void _dragStart(DragStartDetails d) {
    _drag = true;
    _heading = null;
    _pos.stop();
  }

  void _dragUpdate(DragUpdateDetails d) {
    final before = _pos.value >= .5;
    _pos.value = (_pos.value + d.delta.dx / (_width - _knob - _pad * 2)).clamp(0.0, 1.0);
    if (before != (_pos.value >= .5)) TxHaptic.tap();
  }

  void _dragEnd(DragEndDetails d) {
    _drag = false;
    final v = d.primaryVelocity ?? 0;
    _commit(v.abs() > 250 ? v > 0 : _pos.value >= .5);
  }

  void _dragCancel() {
    if (!_drag) return;
    _drag = false;
    _settle();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _enabled;
    return Semantics(
      toggled: widget.value,
      enabled: enabled,
      child: Listener(
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? () => _commit(!widget.value) : null,
          onHorizontalDragStart: enabled ? _dragStart : null,
          onHorizontalDragUpdate: enabled ? _dragUpdate : null,
          onHorizontalDragEnd: enabled ? _dragEnd : null,
          onHorizontalDragCancel: enabled ? _dragCancel : null,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: enabled ? 1 : .5,
            child: SizedBox(
              width: _width,
              height: _height,
              child: AnimatedBuilder(
                animation: _anim,
                builder: (context, _) {
                  final raw = _pos.value;
                  final t = raw.clamp(0.0, 1.0);
                  final overshoot = raw - t;
                  final moving = (_pos.isAnimating ? (_pos.velocity.abs() / 8).clamp(0.0, 1.0) : 0.0);
                  final knobW = _knob + 7 * _squash.value + 4 * moving;
                  final travel = _width - _pad * 2 - knobW;
                  final off = TxDark.isScoped(context) ? TxDark.surface4 : Tx.surface4;
                  return DecoratedBox(
                    decoration: BoxDecoration(color: off, borderRadius: BorderRadius.circular(_height / 2)),
                    child: Stack(clipBehavior: Clip.none, children: [
                      if (t > 0)
                        Positioned.fill(
                          child: Opacity(
                            opacity: Curves.easeInOut.transform(t),
                            child: Transform.scale(
                              scale: .94 + .06 * t,
                              child: DecoratedBox(decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(_height / 2))),
                            ),
                          ),
                        ),
                      Positioned(
                        left: _pad + travel * t + overshoot * 14,
                        top: _pad,
                        width: knobW,
                        height: _knob,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(_knob / 2),
                            boxShadow: [BoxShadow(color: Colors.black.withAlpha(60), blurRadius: 4 + 3 * _squash.value, offset: const Offset(0, 1.5))],
                          ),
                        ),
                      ),
                    ]),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Encabezado de sección.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(16, 22, 16, 10)});

  final String text;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(children: [
        Expanded(child: Text(text, style: Tx.display(19))),
        if (trailing != null) trailing!,
      ]),
    );
  }
}
