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

class AdminAdsScreen extends StatefulWidget {
  const AdminAdsScreen({super.key});

  @override
  State<AdminAdsScreen> createState() => _AdminAdsScreenState();
}

class _AdminAdsScreenState extends State<AdminAdsScreen> {
  String _status = 'pending';
  late Paged<Json> _list = _make();

  Paged<Json> _make() => Paged<Json>('admin/ads', (j) => j, query: {'status': _status});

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

  Future<void> _review(Json ad, bool approve) async {
    final id = asInt(ad['id']);
    String? note;
    if (!approve) {
      note = await prompt(context, tr('Rechazar anuncio'), hint: tr('Motivo'), action: tr('Rechazar'));
      if (note == null) return;
    }
    try {
      final path = approve ? 'admin/ads/$id/approve' : 'admin/ads/$id/reject';
      final body = <String, dynamic>{};
      if (note != null && note.trim().isNotEmpty) body['reason'] = note.trim();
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
      appBar: GlassBar(title: tr('OND-ADS')),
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
                  PillChip(label: tr('Pendientes'), selected: _status == 'pending', onTap: () {
                    _status = 'pending';
                    _reload();
                  }),
                  PillChip(label: tr('Activas'), selected: _status == 'active', onTap: () {
                    _status = 'active';
                    _reload();
                  }),
                  PillChip(label: tr('Historial'), selected: _status == 'done', onTap: () {
                    _status = 'done';
                    _reload();
                  }),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
        itemBuilder: (context, ad, _) {
          final cents = asInt(ad['total_cents']);
          return AdminQueueCard(
            title: asStr(ad['headline'], tr('Anuncio')),
            subtitle: '@${ad['username']}',
            meta: '${tr('Estado')}: ${asStr(ad['status'])} · \$${(cents / 100).toStringAsFixed(2)} · ${asInt(ad['days'])} ${tr('días')}',
            body: asStrOrNull(ad['body']),
            actions: _status == 'pending'
                ? [
                    Expanded(child: SoftButton(label: tr('Rechazar'), icon: CupertinoIcons.xmark, color: Tx.danger, onPressed: () => _review(ad, false))),
                    const SizedBox(width: 8),
                    Expanded(child: GradientButton(label: tr('Aprobar'), height: 40, onPressed: () => _review(ad, true))),
                  ]
                : null,
          );
        },
      ),
    );
  }
}