import 'package:flutter/cupertino.dart';
import '../../widgets/tx_refresh.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_text.dart';

class AdminPushScreen extends StatefulWidget {
  const AdminPushScreen({super.key});

  @override
  State<AdminPushScreen> createState() => _AdminPushScreenState();
}

class _AdminPushScreenState extends State<AdminPushScreen> {
  Json? _data;
  Object? _error;
  final _title = EmojiEditingController();
  final _body = EmojiEditingController();
  final _link = TextEditingController();
  final _user = TextEditingController();
  String _audience = 'all';
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _link.dispose();
    _user.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('admin/push/campaigns');
      if (mounted) setState(() {
        _data = res.map;
        _error = null;
      });
    } catch (e) {
      // La pantalla sigue usable para intentar enviar; el aviso de FCM sale aparte.
      if (mounted) setState(() {
        _error = e;
        _data ??= {'configured': false, 'stats': <String, dynamic>{}, 'campaigns': <dynamic>[]};
      });
    }
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      final body = <String, dynamic>{
        'audience': _audience,
        'title': _title.text.trim(),
        'body': _body.text.trim(),
        if (_link.text.trim().isNotEmpty) 'link': _link.text.trim(),
        if (_audience == 'user') 'username': _user.text.trim(),
      };
      final res = await api.post('admin/push', body);
      if (!mounted) return;
      toast(context, asStr(res.map['message'], tr('Listo.')));
      _title.clear();
      _body.clear();
      _link.clear();
      _user.clear();
      _load();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final campaigns = _data == null ? <Json>[] : asList(_data!['campaigns'], (e) => asMap(e));
    final stats = _data == null ? null : asMap(_data!['stats']);
    final configured = asBool(_data?['configured']);

    return Scaffold(
      appBar: GlassBar(title: tr('Avisos push')),
      body: TxRefresh(
        onRefresh: _load,
        color: Tx.accentSoft,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 48),
          children: [
            if (_error != null) ErrorState(error: _error!, onRetry: _load),
            if (!configured)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(tr('FCM no está configurado en el servidor.'), style: Tx.body(14, color: Tx.warning)),
              ),
            if (stats != null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _chip('${compact(asInt(stats['total']))} ${tr('dispositivos')}'),
                  _chip('${compact(asInt(stats['android']))} Android'),
                  _chip('${compact(asInt(stats['ios']))} iOS'),
                ],
              ),
            const SizedBox(height: 16),
            Text(tr('Nuevo aviso'), style: Tx.display(17)),
            const SizedBox(height: 10),
            SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final a in ['all', 'android', 'ios', 'user'])
                    PillChip(
                      label: tr(a == 'all' ? 'Todos' : a == 'user' ? 'Una persona' : a == 'android' ? 'Android' : 'iPhone'),
                      selected: _audience == a,
                      onTap: () => setState(() => _audience = a),
                    ),
                ],
              ),
            ),
            if (_audience == 'user') ...[
              const SizedBox(height: 8),
              TextField(controller: _user, decoration: fieldDecoration(tr('Usuario (@nombre)'))),
            ],
            const SizedBox(height: 8),
            TextField(controller: _title, maxLength: 80, decoration: fieldDecoration(tr('Título'))),
            const SizedBox(height: 8),
            TextField(controller: _body, maxLength: 240, maxLines: 3, decoration: fieldDecoration(tr('Texto del aviso'))),
            const SizedBox(height: 8),
            TextField(controller: _link, decoration: fieldDecoration(tr('Enlace al abrir (opcional)'))),
            const SizedBox(height: 14),
            GradientButton(
              label: tr('Enviar aviso'),
              icon: CupertinoIcons.paperplane_fill,
              height: 48,
              loading: _sending,
              onPressed: (!_sending && configured) ? _send : null,
            ),
            const SizedBox(height: 24),
            Text(tr('Últimos envíos'), style: Tx.display(17)),
            const SizedBox(height: 10),
            for (final c in campaigns)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Tx.surface1,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Tx.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(asStr(c['title']), style: Tx.body(15, weight: FontWeight.w700)),
                    Text(asStr(c['body']), style: Tx.body(13, color: Tx.muted)),
                    const SizedBox(height: 6),
                    Text(
                      '${asStr(c['status'])} · ${asInt(c['sent'])}/${asInt(c['total'])} · ${timeAgo(asDate(c['created_at']))}',
                      style: Tx.body(12, color: Tx.subtle),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Tx.surface2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Tx.border),
      ),
      child: Text(label, style: Tx.body(12, weight: FontWeight.w600)),
    );
  }
}
