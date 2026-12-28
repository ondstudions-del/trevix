import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/adult_consent.dart';
import 'core/app_lock.dart';
import 'core/appearance.dart';
import 'core/deeplinks.dart';
import 'core/device.dart';
import 'core/i18n.dart';
import 'core/private_chats.dart';
import 'core/network.dart';
import 'core/session.dart';
import 'core/share_in.dart';
import 'core/perf.dart';
import 'core/theme.dart';
import 'core/twemoji.dart';
import 'widgets/liquid_refraction.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installImageCacheTuning();
  DeepLinks.instance.install();
  ShareIn.install();
  privateChats.install();
  AppLock.instance.install();
  await Future.wait([
    Appearance.instance.load(),
    AppLock.instance.load(),
    Lang.instance.load(),
    AdultConsent.instance.load(),
    TwemojiCatalog.ensureLoaded(),
  ]);
  if (Appearance.instance.liquidGlass) unawaited(LiquidRefraction.preload());
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  if (Platform.isAndroid) {
    // De borde a borde como en el iPhone: barras del sistema transparentes sobre el fondo de la app.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  SystemChrome.setSystemUIOverlayStyle(Tx.overlay);
  unawaited(DeviceAccess.installSounds());
  unawaited(NetworkStatus.instance.start());
  unawaited(DataSaver.instance.load());
  runApp(ChangeNotifierProvider(create: (_) => AppState()..start(), child: const TrevixApp()));
}
