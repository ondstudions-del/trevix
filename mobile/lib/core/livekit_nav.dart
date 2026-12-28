import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../screens/livekit/livekit_room_screen.dart';
import '../screens/livekit/outgoing_call_screen.dart';
import '../models/models.dart';
import '../widgets/chat_glass.dart';
import '../widgets/common.dart';
import '../widgets/liquid_glass.dart';
import 'api.dart';
import 'appearance.dart';
import 'i18n.dart';
import 'livekit_api.dart';
import 'nav.dart';
import 'routes.dart';
import 'theme.dart';

/// Inicia una llamada de audio 1:1 (LiveKit). Usado desde chat y perfil.
Future<void> startAudioCallToUser(BuildContext context, User peer) async {
  final lk = LiveKitConfig.of(context);
  if (lk == null || !lk.ready) {
    toast(context, tr('Las llamadas no están disponibles todavía.'));
    return;
  }
  if (!lk.audioCalls) {
    toast(context, tr('Las llamadas de audio están desactivadas.'));
    return;
  }
  try {
    final bundle = await liveKitStartCallBundle(peer.id, 'audio');
    if (!context.mounted) return;
    await showOutgoingLiveKitCall(context, peer: peer, session: bundle.session, kind: 'audio');
  } catch (e) {
    if (context.mounted) toastError(context, e);
  }
}

/// Advertencia antes de entrar a un live +18 (mayores de edad).
Future<bool> confirmAdultLiveEntry(BuildContext context) async {
  final ok = await showCupertinoDialog<bool>(
    context: context,
    builder: (ctx) => CupertinoAlertDialog(
      title: Text(tr('Contenido para adultos (+18)')),
      content: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          tr('Este live puede contener contenido +18 u otro material sensible. ¿Quieres continuar?'),
          style: Tx.body(14, height: 1.35),
        ),
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(tr('Cancelar')),
        ),
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(tr('Entrar al live')),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Abre una sesión live (espectador o reentrada del host).
Future<User?> _visibleLiveHost(String? username) async {
  if (username == null || username.trim().isEmpty) return null;
  try {
    final res = await api.get('users/${Uri.encodeComponent(username.trim())}');
    final profile = Profile.fromJson(res.map);
    if (profile.isBlocked) return null;
    return profile.user;
  } catch (_) {
    return null;
  }
}

/// Aviso de un live que ya terminó, con el perfil de quien transmitía.
Future<void> showEndedLiveDialog(BuildContext context, {User? host}) async {
  final view = await showDialog<bool>(
    context: context,
    barrierColor: Tx.scrim,
    builder: (ctx) {
      final body = Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (host != null) ...[
              Avatar(
                user: host,
                size: 72,
                onTap: () => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: 12),
              NameLine(user: host, size: 17, weight: FontWeight.w700),
              const SizedBox(height: 2),
              Text('@${host.username}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(14, color: Tx.onGlassMuted)),
              const SizedBox(height: 18),
            ],
            Text(tr('El live ha terminado'), textAlign: TextAlign.center, style: Tx.display(20, weight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              tr('Esta transmisión ya no está disponible.'),
              textAlign: TextAlign.center,
              style: Tx.body(14, color: Tx.onGlassMuted, height: 1.35),
            ),
            const SizedBox(height: 20),
            if (host != null) ...[
              GradientButton(
                label: tr('Ver perfil'),
                height: 44,
                onPressed: () => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: 8),
            ],
            SoftButton(
              label: tr('Cerrar'),
              height: 44,
              expand: true,
              onPressed: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      );
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Appearance.instance.liquidGlass
              ? TxDark.unscope(
                  ctx,
                  LiquidGlassPane(
                    borderRadius: BorderRadius.circular(Tx.radiusLg),
                    frosted: true,
                    dark: Tx.isDark,
                    fill: Tx.alpha(Tx.surface1, .72),
                    child: SingleChildScrollView(child: body),
                  ),
                )
              : ChatGlass(
                  radius: Tx.radiusLg,
                  original: (child) => DecoratedBox(
                    decoration: BoxDecoration(
                      color: Tx.surface1,
                      borderRadius: BorderRadius.circular(Tx.radiusLg),
                      border: Border.all(color: Tx.border),
                    ),
                    child: child,
                  ),
                  child: SingleChildScrollView(child: body),
                ),
        ),
      );
    },
  );
  if (view == true && host != null && context.mounted) {
    await openProfile(context, host.username);
  }
}

Future<void> openLiveSession(
  BuildContext context,
  int sessionId, {
  String? title,
  bool video = true,
  String? hostUsername,
}) async {
  if (sessionId <= 0) {
    final host = await _visibleLiveHost(hostUsername);
    if (context.mounted) await showEndedLiveDialog(context, host: host);
    return;
  }
  LiveKitSession preview;
  try {
    preview = await liveKitShow(sessionId);
  } catch (e) {
    if (!context.mounted) return;
    if (e is ApiException && e.status == 404 && (hostUsername ?? '').isNotEmpty) {
      final host = await _visibleLiveHost(hostUsername);
      if (context.mounted) await showEndedLiveDialog(context, host: host);
      return;
    }
    toastError(context, e);
    return;
  }
  if (!context.mounted) return;
  if (preview.isLive && const ['ended', 'declined', 'missed'].contains(preview.status)) {
    final host = preview.hostUser ?? await _visibleLiveHost(hostUsername);
    if (context.mounted) await showEndedLiveDialog(context, host: host);
    return;
  }
  if (preview.isAdult && !preview.isHost) {
    final ok = await confirmAdultLiveEntry(context);
    if (!ok || !context.mounted) return;
  }
  try {
    final join = await liveKitJoinToken(sessionId);
    if (!context.mounted) return;
    await push(
      context,
      LiveKitRoomScreen(
        join: join,
        title: title ?? join.session.title ?? tr('En vivo'),
        video: join.session.liveMode != 'voice_chat',
        mode: LiveKitRoomMode.live,
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    if (preview.isLive && e is ApiException && (e.field('reason') == 'live_ended' || e.status == 410 || e.status == 403)) {
      LiveKitSession? current;
      try {
        current = await liveKitShow(sessionId);
      } catch (_) {}
      if (!context.mounted) return;
      if (current != null && current.isLive && current.status == 'ended') {
        await showEndedLiveDialog(context, host: current.hostUser);
        return;
      }
    }
    toastError(context, e);
  }
}