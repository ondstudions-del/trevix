import 'package:flutter/cupertino.dart';
import '../../widgets/tx_refresh.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/settings_tiles.dart';

/// Estado de la cuenta: advertencias del equipo de moderación (me/warnings). Las vigentes de los últimos días
/// impiden pedir el verificado.
class AccountStatusScreen extends StatefulWidget {
  const AccountStatusScreen({super.key});

  @override
  State<AccountStatusScreen> createState() => _AccountStatusScreenState();
}

class _AccountStatusScreenState extends State<AccountStatusScreen> {
  Json? _data;
  List<Json> _appeals = const [];
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('me/warnings');
      var appeals = _appeals;
      try {
        appeals = (await api.get('me/appeals')).list;
      } catch (_) {}
      if (mounted) {
        setState(() {
          _data = res.map;
          _appeals = appeals;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _appeal(Json w) async {
    final message = await prompt(
      context,
      tr('Apelar advertencia'),
      hint: tr('Cuéntanos por qué crees que es un error'),
      message: asStr(w['reason']),
      action: tr('Enviar apelación'),
      maxLength: 1000,
      multiline: true,
    );
    if (message == null || !mounted) return;
    try {
      final res = await api.post('me/appeals', {'warning_id': asInt(w['id']), 'message': message});
      if (mounted) toast(context, asStr(res.map['message']));
      await _load();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  bool _canAppeal(Json w) {
    if (asBool(w['revoked']) || !asBool(w['active'])) return false;
    return !_appeals.any((a) => asInt(a['warning_id']) == asInt(w['id']) && asStr(a['status']) != 'rejected');
  }

  static const _about = {
    'post': 'Por una publicación',
    'comment': 'Por un comentario',
    'message': 'Por un mensaje',
    'story': 'Por una historia',
    'community': 'Por una comunidad',
    'group': 'Por un grupo',
  };

  static const _parts = {
    'messages': 'enviar mensajes',
    'posts': 'publicar',
    'stories': 'subir historias',
    'comments': 'comentar',
    'gifts': 'enviar regalos',
    'profile': 'cambiar el perfil',
    'communities': 'unirse a grupos o comunidades',
  };

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      appBar: GlassBar(title: tr('Estado de la cuenta')),
      body: data == null
          ? (_error != null ? ErrorState(error: _error!, onRetry: _load) : const Loading())
          : TxRefresh(onRefresh: _load, color: Tx.accentSoft, child: _content(data)),
    );
  }

  Widget _content(Json data) {
    final warnings = asList(data['warnings'], (j) => j);
    final active = asInt(data['active_count']);
    final days = asInt(data['days'], 30);
    final ok = active == 0;
    final restriction = context.watch<AppState>().me?.restriction;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 60), children: [
      if (restriction != null) ...[
        Panel(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(CupertinoIcons.lock_fill, color: Tx.danger, size: 28),
              const SizedBox(width: 10),
              Expanded(child: Text(tr('Tu cuenta está restringida'), style: Tx.body(17, weight: FontWeight.w700, color: Tx.danger))),
            ]),
            const SizedBox(height: 8),
            Text(tr('Motivo: {reason}', {'reason': asStr(restriction['reason'], tr('Normas de la plataforma'))}), style: Tx.body(14, height: 1.35)),
            const SizedBox(height: 4),
            Text(tr('Hasta: {until}', {'until': asStr(restriction['until_label'], asStr(restriction['until']))}), style: Tx.body(13.5, color: Tx.muted)),
            if (restriction['parts'] is List && (restriction['parts'] as List).isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(tr('No puedes: {parts}', {'parts': (restriction['parts'] as List).map((p) => tr(_parts['$p'] ?? '$p')).join(', ')}), style: Tx.body(13, color: Tx.muted)),
            ],
          ]),
        ),
        const SizedBox(height: 12),
      ],
      Panel(
        gradient: true,
        padding: const EdgeInsets.all(18),
        child: Row(children: [
          Icon(ok ? CupertinoIcons.checkmark_shield_fill : CupertinoIcons.exclamationmark_triangle_fill, color: ok ? Tx.success : Tx.warning, size: 34),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ok ? tr('Tu cuenta está en regla') : plural(active, 'advertencia vigente', 'advertencias vigentes'), style: Tx.body(17, weight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(
                ok
                    ? tr('No tienes advertencias en los últimos {days} días.', {'days': days})
                    : tr('Mientras tengas advertencias de los últimos {days} días no podrás pedir el verificado. Si se repiten, el equipo puede suspender tu cuenta.', {'days': days}),
                style: Tx.body(13.5, color: Tx.muted, height: 1.35),
              ),
            ]),
          ),
        ]),
      ),
      if (warnings.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 40),
          child: EmptyState(icon: CupertinoIcons.checkmark_seal, title: tr('Sin advertencias'), message: tr('Nunca has recibido una advertencia. ¡Sigue así!')),
        )
      else
        SettingsGroup(title: tr('Historial'), children: [
          for (final w in warnings)
            SettingsRow(
              icon: asBool(w['revoked'])
                  ? CupertinoIcons.arrow_uturn_left_circle
                  : asBool(w['active'])
                      ? CupertinoIcons.exclamationmark_triangle_fill
                      : CupertinoIcons.clock,
              color: asBool(w['revoked'])
                  ? Tx.subtle
                  : asBool(w['active'])
                      ? Tx.warning
                      : Tx.muted,
              label: asStr(w['reason']),
              subtitle: [
                if (_about.containsKey(asStr(w['about']))) tr(_about[asStr(w['about'])]!),
                timeAgo(asDate(w['created_at'])),
                if (asBool(w['revoked'])) tr('Retirada por el equipo') else if (asBool(w['active'])) tr('Vigente') else tr('Ya no cuenta'),
                if (_canAppeal(w)) tr('Toca para apelar'),
              ].whereType<String>().join(' · '),
              onTap: _canAppeal(w) ? () => _appeal(w) : null,
            ),
        ]),
      if (_appeals.isNotEmpty)
        SettingsGroup(title: tr('Tus apelaciones'), children: [
          for (final a in _appeals)
            SettingsRow(
              icon: switch (asStr(a['status'])) {
                'accepted' => CupertinoIcons.checkmark_shield_fill,
                'rejected' => CupertinoIcons.xmark_shield_fill,
                _ => CupertinoIcons.clock,
              },
              color: switch (asStr(a['status'])) { 'accepted' => Tx.success, 'rejected' => Tx.danger, _ => Tx.warning },
              label: switch (asStr(a['status'])) {
                'accepted' => tr('Apelación aceptada'),
                'rejected' => tr('Apelación rechazada'),
                _ => tr('Apelación en revisión'),
              },
              subtitle: [
                asStr(a['sanction_reason']),
                asStr(a['resolution_note']),
                timeAgo(asDate(a['created_at'])),
              ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
            ),
        ]),
      SettingsGroup(children: [
        SettingsRow(
          icon: CupertinoIcons.doc_text,
          color: Tx.muted,
          label: tr('Términos y normas de la comunidad'),
          onTap: () => openInApp(context, AppConfig.web('legal.php?doc=terminos')),
        ),
      ]),
    ]);
  }
}
