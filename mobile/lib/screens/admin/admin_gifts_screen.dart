import 'package:flutter/cupertino.dart';
import '../../widgets/tx_refresh.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';

class AdminGiftsScreen extends StatefulWidget {
  const AdminGiftsScreen({super.key});

  @override
  State<AdminGiftsScreen> createState() => _AdminGiftsScreenState();
}

class _AdminGiftsScreenState extends State<AdminGiftsScreen> {
  List<Json> _items = [];
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await api.get('admin/gifts');
      if (!mounted) return;
      setState(() {
        _items = res.list;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GlassBar(title: tr('Regalos')),
      body: TxRefresh(
        onRefresh: _load,
        color: Tx.accentSoft,
        child: _loading
            ? const Center(child: CupertinoActivityIndicator())
            : _error != null
                ? ListView(children: [ErrorState(error: _error!, onRetry: _load)])
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 48),
                    itemCount: _items.length,
                    itemBuilder: (context, i) {
                      final g = _items[i];
                      final active = asBool(g['is_active']);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Tx.surface1,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Tx.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(asStr(g['name']), style: Tx.body(16, weight: FontWeight.w700)),
                                  Text(
                                    '${asStr(g['category_name'], tr('Sin categoría'))} · \$${(asInt(g['price_cents']) / 100).toStringAsFixed(2)}',
                                    style: Tx.body(13, color: Tx.muted),
                                  ),
                                  Text(
                                    '${compact(asInt(g['sends_count']))} ${tr('envíos')} · ${compact(asInt(g['stored_count']))} ${tr('en inventario')}',
                                    style: Tx.body(12, color: Tx.subtle),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Tx.alpha(active ? Tx.success : Tx.muted, .12),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                active ? tr('Activo') : tr('Inactivo'),
                                style: Tx.body(11.5, weight: FontWeight.w700, color: active ? Tx.success : Tx.muted),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
