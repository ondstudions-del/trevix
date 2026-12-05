import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/paged.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/paged_view.dart';
import 'admin_appeals_screen.dart';

class AdminSupportScreen extends StatefulWidget {
  const AdminSupportScreen({super.key});

  @override
  State<AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<AdminSupportScreen> {
  String _status = 'open';
  late Paged<Json> _list = _make();

  Paged<Json> _make() => Paged<Json>('admin/support', (j) => j, query: {'status': _status});

  void _reload() {
    final old = _list;
    setState(() => _list = _make());
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  Future<void> _toggle(Json t, bool close) async {
    final id = asInt(t['id']);
    if (close) {
      final ok = await showCupertinoDialog<bool>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(tr('Cerrar solicitud')),
          content: Text(tr('Marcará el ticket como resuelto.'), style: Tx.body(14)),
          actions: [
            CupertinoDialogAction(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancelar'))),
            CupertinoDialogAction(isDefaultAction: true, onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Cerrar'))),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      final res = await api.post(close ? 'admin/support/$id/close' : 'admin/support/$id/reopen', {});
      if (!mounted) return;
      toast(context, asStr(res.map['message'], tr('Listo.')));
      _list.refresh();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GlassBar(title: tr('Soporte IX')),
      body: PagedView<Json>(
        paged: _list,
        header: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: Text(
                tr('Cola de consultas registradas por IX. Responde desde el chat de soporte o cierra cuando esté resuelto.'),
                style: Tx.body(13, color: Tx.muted),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                children: [
                  PillChip(label: tr('Abiertas'), selected: _status == 'open', onTap: () {
                    _status = 'open';
                    _reload();
                  }),
                  PillChip(label: tr('Cerradas'), selected: _status == 'closed', onTap: () {
                    _status = 'closed';
                    _reload();
                  }),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
        itemBuilder: (context, t, _) {
          final priority = asStr(t['priority']);
          return AdminQueueCard(
            title: asStr(t['display_name'], asStr(t['username'])),
            subtitle: '@${t['username']} · ${tr(asStr(t['category']))}',
            meta: '${tr('Prioridad')}: $priority · ${timeAgo(asDate(t['updated_at']))}',
            body: asStr(t['summary'], asStr(t['excerpt'])),
            leading: NetImage(asStrOrNull(t['avatar_path']), width: 44, height: 44, radius: 22),
            onTap: () {
              final conv = asInt(t['conversation_id']);
              if (conv > 0) openChat(context, conv);
            },
            actions: [
              if (_status == 'open')
                Expanded(child: SoftButton(label: tr('Cerrar'), icon: CupertinoIcons.checkmark_seal, onPressed: () => _toggle(t, true)))
              else
                Expanded(child: GradientButton(label: tr('Reabrir'), height: 40, onPressed: () => _toggle(t, false))),
              const SizedBox(width: 8),
              SoftButton(
                label: tr('Chat'),
                icon: CupertinoIcons.chat_bubble_2,
                onPressed: () {
                  final conv = asInt(t['conversation_id']);
                  if (conv > 0) openChat(context, conv);
                },
              ),
            ],
          );
        },
      ),
    );
  }
}