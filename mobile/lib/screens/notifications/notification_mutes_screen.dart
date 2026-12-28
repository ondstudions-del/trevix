import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/settings_tiles.dart';
import '../../widgets/tx_refresh.dart';

/// Silencios de avisos y sugerencias descartadas; cada uno se puede deshacer.
class NotificationMutesScreen extends StatefulWidget {
  const NotificationMutesScreen({super.key});

  @override
  State<NotificationMutesScreen> createState() => _NotificationMutesScreenState();
}

class _NotificationMutesScreenState extends State<NotificationMutesScreen> {
  List<Json>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('notifications/mutes');
      if (mounted) {
        setState(() {
          _items = List.of(res.list);
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _undo(Json m) async {
    try {
      await api.delete('notifications/mutes/${asStr(m['kind'])}/${asInt(m['ref_id'])}');
      if (!mounted) return;
      setState(() => _items?.remove(m));
      toast(context, asStr(m['kind']).startsWith('dismiss_') ? tr('Volveremos a sugerírtelo.') : tr('Avisos reactivados.'));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Widget _row(Json m) {
    final kind = asStr(m['kind']);
    final url = asStrOrNull(m['avatar_url']);
    final community = kind == 'community' || kind == 'dismiss_comm';
    final group = kind == 'group' || kind == 'dismiss_group';
    return SettingsRow(
      icon: community ? CupertinoIcons.person_3_fill : (group ? CupertinoIcons.chat_bubble_2_fill : CupertinoIcons.person_fill),
      color: Tx.muted,
      leading: url == null || url.isEmpty ? null : NetImage(url, width: 32, height: 32, radius: community ? Tx.radiusSm : 16),
      label: asStr(m['name']),
      subtitle: community ? tr('Comunidad') : (group ? tr('Grupo') : tr('Persona')),
      trailing: TextButton(
        onPressed: () => _undo(m),
        child: Text(tr('Deshacer'), style: Tx.body(13.5, weight: FontWeight.w700, color: Tx.accent)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final muted = items?.where((m) => !asStr(m['kind']).startsWith('dismiss_')).toList() ?? const <Json>[];
    final dismissed = items?.where((m) => asStr(m['kind']).startsWith('dismiss_')).toList() ?? const <Json>[];
    return Scaffold(
      appBar: GlassBar(title: tr('Avisos silenciados')),
      body: items == null
          ? (_error != null ? ErrorState(error: _error!, onRetry: _load) : const Loading())
          : TxRefresh(
              onRefresh: _load,
              color: Tx.accentSoft,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 60),
                children: [
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 60),
                      child: EmptyState(
                        icon: CupertinoIcons.bell,
                        title: tr('No tienes avisos silenciados'),
                        message: tr('Desliza una notificación y toca «Más» para silenciar a una persona, comunidad o grupo.'),
                      ),
                    ),
                  if (muted.isNotEmpty) SettingsGroup(title: tr('Silenciados'), children: muted.map(_row).toList()),
                  if (dismissed.isNotEmpty) SettingsGroup(title: tr('Sugerencias descartadas'), children: dismissed.map(_row).toList()),
                ],
              ),
            ),
    );
  }
}
