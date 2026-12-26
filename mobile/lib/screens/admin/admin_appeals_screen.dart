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

class AdminAppealsScreen extends StatefulWidget {
  const AdminAppealsScreen({super.key});

  @override
  State<AdminAppealsScreen> createState() => _AdminAppealsScreenState();
}

class _AdminAppealsScreenState extends State<AdminAppealsScreen> {
  String _status = 'pending';
  late Paged<Json> _list = _make();

  Paged<Json> _make() => Paged<Json>('admin/appeals', (j) => j, query: {'status': _status});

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

  Future<void> _resolve(Json a, bool accept) async {
    final id = asInt(a['id']);
    String? note;
    if (!accept) {
      note = await prompt(
        context,
        tr('Rechazar apelación'),
        hint: tr('Motivo (mín. 5 caracteres)'),
        action: tr('Rechazar'),
        multiline: true,
      );
      if (note == null || note.trim().length < 5) {
        if (note != null && mounted) toast(context, tr('Escribe el motivo del rechazo (al menos 5 caracteres).'), error: true);
        return;
      }
    } else {
      note = await prompt(
        context,
        tr('Aceptar apelación'),
        hint: tr('Nota interna (opcional)'),
        action: tr('Aceptar'),
        required: false,
        maxLength: 255,
      );
      if (note == null) return;
    }
    try {
      final path = accept ? 'admin/appeals/$id/accept' : 'admin/appeals/$id/reject';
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
      appBar: GlassBar(title: tr('Apelaciones')),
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
        itemBuilder: (context, a, _) {
          final type = asStr(a['type']);
          return _AdminCard(
            title: '@${a['username']}',
            subtitle: switch (type) {
              'suspension' => tr('Suspensión de cuenta'),
              'deletion' => tr('Eliminación de cuenta'),
              _ => tr('Advertencia'),
            },
            meta: timeAgo(asDate(a['created_at'])),
            body: asStr(a['message']),
            onProfile: () => openProfile(context, asStr(a['username'])),
            actions: _status == 'pending'
                ? [
                    SoftButton(label: tr('Rechazar'), icon: CupertinoIcons.xmark, color: Tx.danger, onPressed: () => _resolve(a, false)),
                    const SizedBox(width: 8),
                    Expanded(child: GradientButton(label: tr('Aceptar'), height: 40, onPressed: () => _resolve(a, true))),
                  ]
                : null,
          );
        },
      ),
    );
  }
}

/// Tarjeta reutilizable en colas del panel.
class AdminQueueCard extends StatelessWidget {
  const AdminQueueCard({
    super.key,
    required this.title,
    this.subtitle,
    this.meta,
    this.body,
    this.leading,
    this.actions,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? meta;
  final String? body;
  final Widget? leading;
  final List<Widget>? actions;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return _AdminCard(
      title: title,
      subtitle: subtitle,
      meta: meta,
      body: body,
      leading: leading,
      actions: actions,
      onTap: onTap,
    );
  }
}

class _AdminCard extends StatelessWidget {
  const _AdminCard({
    required this.title,
    this.subtitle,
    this.meta,
    this.body,
    this.leading,
    this.actions,
    this.onProfile,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? meta;
  final String? body;
  final Widget? leading;
  final List<Widget>? actions;
  final VoidCallback? onProfile;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      decoration: BoxDecoration(
        color: Tx.surface1,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Tx.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (leading != null) ...[leading!, const SizedBox(width: 12)],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onTap: onProfile,
                            child: Text(title, style: Tx.body(16, weight: FontWeight.w700)),
                          ),
                          if (subtitle != null) Text(subtitle!, style: Tx.body(13, color: Tx.accent)),
                          if (meta != null) Text(meta!, style: Tx.body(12, color: Tx.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
                if (body != null && body!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(body!, style: Tx.body(14, color: Tx.text)),
                ],
                if (actions != null) ...[
                  const SizedBox(height: 12),
                  Row(children: actions!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}