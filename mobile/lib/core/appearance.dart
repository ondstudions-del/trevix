import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_icon.dart';
import 'brand_theme.dart';
import 'i18n.dart';
import 'theme.dart';

/// Modo de color: el del sistema, claro u oscuro.
enum ThemeChoice { system, light, dark }

/// Apariencia y accesibilidad. Se guardan en el teléfono (son del dispositivo, no de la cuenta).
class Appearance extends ChangeNotifier {
  Appearance._();

  static final instance = Appearance._();

  static const textScales = <double>[0, .9, 1, 1.15, 1.3];
  static List<String> get textScaleLabels => [tr('Del sistema'), tr('Pequeño'), tr('Mediano'), tr('Grande'), tr('Muy grande')];

  ThemeChoice choice = ThemeChoice.system;
  BrandTheme brand = BrandTheme.trevix;
  AppIconChoice appIcon = AppIconChoice.original;

  /// 0 = tamaño del sistema; el resto multiplica el tamaño base.
  double textScale = 0;
  bool boldText = false;
  bool reduceMotion = false;
  bool highContrast = false;

  /// Oculta el carrusel «De tus comunidades» del inicio.
  bool hideCommunityFeed = false;

  /// Traduce al idioma de la app los mensajes de los chats y grupos escritos en otro idioma.
  bool chatTranslation = true;

  /// Liquid glass en toda la app: botones, secciones, acciones, barras y hojas. En iOS viene activo; en Android, apagado.
  bool liquidGlass = defaultTargetPlatform == TargetPlatform.iOS;

  /// Transparencia del liquid glass: 0 esmerilado, 1 lo más claro.
  static const defaultGlassClarity = .6;
  double glassClarity = defaultGlassClarity;

  /// -1 (esmerilado) a 1 (más transparente); 0 es el aspecto original.
  double get glassShift => shiftOf(glassClarity);

  static double shiftOf(double clarity) => clarity >= defaultGlassClarity
      ? (clarity - defaultGlassClarity) / (1 - defaultGlassClarity)
      : (clarity - defaultGlassClarity) / defaultGlassClarity;

  Brightness _platform = Brightness.dark;

  Brightness get brightness => switch (choice) {
        ThemeChoice.light => Brightness.light,
        ThemeChoice.dark => Brightness.dark,
        ThemeChoice.system => _platform,
      };

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    choice = ThemeChoice.values.firstWhere((c) => c.name == p.getString('trevix_theme'), orElse: () => ThemeChoice.system);
    brand = BrandTheme.values.firstWhere((c) => c.name == p.getString('trevix_brand'), orElse: () => BrandTheme.trevix);
    appIcon = AppIconChoice.values.firstWhere((c) => c.name == p.getString('trevix_app_icon'), orElse: () => AppIconChoice.original);
    final scale = p.getDouble('trevix_text_scale') ?? 0;
    textScale = textScales.contains(scale) ? scale : 0;
    boldText = p.getBool('trevix_bold_text') ?? false;
    reduceMotion = p.getBool('trevix_reduce_motion') ?? false;
    highContrast = p.getBool('trevix_high_contrast') ?? false;
    hideCommunityFeed = p.getBool('trevix_hide_community_feed') ?? false;
    chatTranslation = p.getBool('trevix_chat_translation') ?? true;
    liquidGlass = p.getBool('trevix_liquid_glass') ?? defaultTargetPlatform == TargetPlatform.iOS;
    glassClarity = (p.getDouble('trevix_glass_clarity') ?? defaultGlassClarity).clamp(0.0, 1.0);
    _platform = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    _apply();
    // Solo reaplicar si el lanzador no coincide (evitar thrash disable/enable en cada arranque).
    try {
      final native = await AppIcons.current();
      if (!appIcon.matchesNative(native)) {
        await AppIcons.set(appIcon);
      }
    } catch (e, st) {
      developer.log('No se pudo reaplicar el icono al arrancar', error: e, stackTrace: st, name: 'trevix.icon');
    }
  }

  /// El sistema cambió entre claro y oscuro (solo importa en «Del sistema»).
  void platformChanged(Brightness b) {
    if (b == _platform) return;
    _platform = b;
    if (choice == ThemeChoice.system) _changed();
  }

  Future<void> setChoice(ThemeChoice c) async {
    choice = c;
    _changed();
    (await SharedPreferences.getInstance()).setString('trevix_theme', c.name);
  }

  Future<void> setBrand(BrandTheme b) async {
    brand = b;
    _changed();
    (await SharedPreferences.getInstance()).setString('trevix_brand', b.name);
  }

  Future<void> setAppIcon(AppIconChoice icon) async {
    await AppIcons.set(icon);
    appIcon = icon;
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('trevix_app_icon', icon.name);
  }

  Future<void> setTextScale(double s) async {
    textScale = s;
    _changed();
    (await SharedPreferences.getInstance()).setDouble('trevix_text_scale', s);
  }

  Future<void> setBoldText(bool v) async {
    boldText = v;
    _changed();
    (await SharedPreferences.getInstance()).setBool('trevix_bold_text', v);
  }

  Future<void> setReduceMotion(bool v) async {
    reduceMotion = v;
    _changed();
    (await SharedPreferences.getInstance()).setBool('trevix_reduce_motion', v);
  }

  Future<void> setHighContrast(bool v) async {
    highContrast = v;
    _changed();
    (await SharedPreferences.getInstance()).setBool('trevix_high_contrast', v);
  }

  Future<void> setHideCommunityFeed(bool v) async {
    hideCommunityFeed = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('trevix_hide_community_feed', v);
  }

  Future<void> setChatTranslation(bool v) async {
    chatTranslation = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('trevix_chat_translation', v);
  }

  Future<void> setLiquidGlass(bool v) async {
    liquidGlass = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('trevix_liquid_glass', v);
  }

  Future<void> setGlassClarity(double v) async {
    glassClarity = v.clamp(0.0, 1.0);
    notifyListeners();
    (await SharedPreferences.getInstance()).setDouble('trevix_glass_clarity', glassClarity);
  }

  void _apply() => Tx.use(TxPalette.resolve(brightness, highContrast: highContrast), brand: brand.colors);

  void _changed() {
    _apply();
    notifyListeners();
  }

  /// Ajustes de accesibilidad sobre los del sistema (tamaño, negrita, movimiento y contraste).
  MediaQueryData apply(MediaQueryData m) => m.copyWith(
        textScaler: textScale == 0 ? m.textScaler.clamp(maxScaleFactor: 1.6) : TextScaler.linear(textScale),
        boldText: boldText || m.boldText,
        disableAnimations: reduceMotion || m.disableAnimations,
        highContrast: highContrast || m.highContrast,
      );

  /// «Reducir movimiento» de la app o del sistema.
  static bool motionReduced(BuildContext context) => instance.reduceMotion || MediaQuery.of(context).disableAnimations;
}
