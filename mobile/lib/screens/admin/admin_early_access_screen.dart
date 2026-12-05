import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/paged.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/paged_view.dart';
import 'admin_appeals_screen.dart';

class AdminEarlyAccessScreen extends StatefulWidget {
  const AdminEarlyAccessScreen({super.key});

  @override
  State<AdminEarlyAccessScreen> createState() => _AdminEarlyAccessScreenState();
}

class _AdminEarlyAccessScreenState extends State<AdminEarlyAccessScreen> {
  String _status = 'pending';
  late Paged<Json> _list = _make();

  Paged<Json> _make() => Paged<Json>('admin/early-access', (j) => j, query: {'status': _status});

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

  Future<void> _decide(Json row, bool accept) async {
    final id = asInt(row['id']);
    final note = await prompt(
      context,
      accept ? tr('Aceptar acceso anticipado') : tr('Rechazar solicitud'),
      hint: tr('Nota (opcional)'),
      action: accept ? tr('Aceptar') : tr('Rechazar'),
      required: false,
      maxLength: 500,
    );
    if (note == null) return;
    try {
      final path = accept ? 'admin/early-access/$id/accept' : 'admin/early-access/$id/reject';
      final body = <String, dynamic>{};
      if (note.trim().isNotEmpty) body['note'] = note.trim();
      final res = await api.post(path, body);
      if (!mounted) return;
      toast(context, asStr(res.map['message'], tr('Listo.')));
      _list.remove((x) => asInt(x['id']) == id);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GlassBar(title: tr('Acceso Anticipado')),
      body: PagedView<Json>(
        paged: _list,
        header: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                children: [
                  for (final s in ['pending', 'accepted', 'rejected'])
                    PillChip(
                      label: tr(s == 'pending' ? 'Pendientes' : s == 'accepted' ? 'Aceptadas' : 'Rechazadas'),
                      selected: _status == s,
                      onTap: () {
                        _status = s;
                        _reload();
                      },
                    ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
        itemBuilder: (context, row, _) => AdminQueueCard(
          title: asStr(row['full_name']),
          subtitle: asStr(row['email']),
          meta: timeAgo(asDate(row['created_at'])),
          actions: _status == 'pending'
              ? [
                  Expanded(child: SoftButton(label: tr('Rechazar'), icon: CupertinoIcons.xmark, color: Tx.danger, onPressed: () => _decide(row, false))),
                  const SizedBox(width: 8),
                  Expanded(child: GradientButton(label: tr('Aceptar'), height: 40, onPressed: () => _decide(row, true))),
                ]
              : null,
        ),
      ),
    );
  }
}