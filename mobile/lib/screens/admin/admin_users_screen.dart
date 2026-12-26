import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/paged.dart';
import '../../core/routes.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/paged_view.dart';
import 'admin_user_screen.dart';

/// Búsqueda y listado de cuentas (equipo).
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  final _q = TextEditingController();
  String? _role;
  String? _status;
  late Paged<Json> _list = _make();

  Paged<Json> _make() => Paged<Json>(
        'admin/users',
        (j) => j,
        query: {
          if (_q.text.trim().isNotEmpty) 'q': _q.text.trim(),
          if (_role != null) 'role': _role!,
          if (_status != null) 'status': _status!,
        },
      );

  void _reload() {
    final old = _list;
    setState(() => _list = _make());
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    _q.dispose();
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GlassBar(
        title: tr('Usuarios'),
        actions: [
          if (context.select<AppState, bool>((s) => s.me?.isAdmin ?? false))
            IconButton(
              tooltip: tr('Cuentas ancladas'),
              icon: Icon(CupertinoIcons.pin_fill, color: Tx.accent, size: 20),
              onPressed: () => push(context, const AdminAnchoredScreen()),
            ),
        ],
      ),
      body: PagedView<Json>(
        paged: _list,
        header: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: TextField(
                controller: _q,
                style: Tx.body(15),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _reload(),
                decoration: fieldDecoration(tr('Buscar @usuario o nombre')).copyWith(
                  suffixIcon: IconButton(icon: const Icon(CupertinoIcons.search), onPressed: _reload),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 50,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                children: [
                  PillChip(label: tr('Todos'), selected: _role == null && _status == null, onTap: () {
                    _role = null;
                    _status = null;
                    _reload();
                  }),
                  PillChip(label: tr('Suspendidos'), selected: _status == 'suspended', onTap: () {
                    _status = _status == 'suspended' ? null : 'suspended';
                    _reload();
                  }),
                  PillChip(label: tr('Restringidos'), selected: _status == 'restricted', onTap: () {
                    _status = _status == 'restricted' ? null : 'restricted';
                    _reload();
                  }),
                  PillChip(label: tr('En eliminación'), selected: _status == 'pending_deletion', onTap: () {
                    _status = _status == 'pending_deletion' ? null : 'pending_deletion';
                    _reload();
                  }),
                  PillChip(label: tr('Moderadores'), selected: _role == 'moderator', onTap: () {
                    _role = _role == 'moderator' ? null : 'moderator';
                    _reload();
                  }),
                  PillChip(label: tr('Administradores'), selected: _role == 'admin', onTap: () {
                    _role = _role == 'admin' ? null : 'admin';
                    _reload();
                  }),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
        itemBuilder: (context, u, _) {
          final user = User.fromJson(u);
          final role = asStr(u['role']);
          final status = asStr(u['status']);
          final restrictedUntil = asDate(u['restricted_until']);
          final restricted = restrictedUntil != null && restrictedUntil.isAfter(DateTime.now());
          final reports = asInt(u['open_reports']);
          final tags = [
            if (role == 'admin') (tr('Administrador'), Tx.accent),
            if (role == 'moderator') (tr('Moderador'), Tx.accent),
            if (status == 'suspended') (tr('Suspendida'), Tx.danger),
            if (status == 'deactivated') (tr('Desactivada'), Tx.muted),
            if (status == 'pending_deletion') (tr('En eliminación'), Tx.danger),
            if (restricted) (tr('Restringida'), Tx.warning),
            if (reports > 0) (plural(reports, 'reporte', 'reportes'), Tx.warning),
          ];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () async {
                  await push(context, AdminUserScreen(userId: user.id));
                  _list.refresh();
                },
                child: Ink(
                  decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(16), border: Border.all(color: Tx.border)),
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Avatar(user: user, size: 50, onTap: () => openProfile(context, user.username)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        NameLine(user: user, size: 15),
                        Text(
                          '@${user.username} · ${plural(asInt(u['followers_count']), 'seguidor', 'seguidores')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Tx.body(12.5, color: Tx.muted),
                        ),
                        if (tags.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Wrap(spacing: 5, runSpacing: 4, children: [
                            for (final (label, color) in tags)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(color: Tx.alpha(color, .14), borderRadius: BorderRadius.circular(Tx.radiusSm)),
                                child: Text(label, style: Tx.body(11, weight: FontWeight.w600, color: color)),
                              ),
                          ]),
                        ],
                      ]),
                    ),
                    Icon(CupertinoIcons.chevron_forward, size: 16, color: Tx.subtle),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Cuentas ancladas (solo administradores): toda cuenta nueva las sigue al registrarse.
class AdminAnchoredScreen extends StatefulWidget {
  const AdminAnchoredScreen({super.key});

  @override
  State<AdminAnchoredScreen> createState() => _AdminAnchoredScreenState();
}

class _AdminAnchoredScreenState extends State<AdminAnchoredScreen> {
  List<Json>? _items;
  Object? _error;
  int _max = 20;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('admin/anchored');
      if (!mounted) return;
      setState(() {
        _items = res.list;
        _max = asInt(res.meta['max'], 20);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _remove(Json u) async {
    try {
      final res = await api.delete('admin/users/${asInt(u['id'])}/anchor');
      if (!mounted) return;
      toast(context, asStr(res.map['message'], tr('Listo.')));
      await _load();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: GlassBar(title: tr('Cuentas ancladas')),
      body: items == null
          ? (_error != null ? ErrorState(error: _error!, onRetry: _load) : const Loading())
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 48),
              children: [
                Text(
                  tr('Toda cuenta nueva sigue automáticamente a estas cuentas al registrarse. Puedes anclar hasta {n}. Ancla una cuenta desde su ficha en Usuarios.', {'n': '$_max'}),
                  style: Tx.body(13.5, color: Tx.muted, height: 1.35),
                ),
                const SizedBox(height: 14),
                if (items.isEmpty)
                  EmptyState(icon: CupertinoIcons.pin, title: tr('Sin cuentas ancladas'))
                else
                  for (final u in items)
                    Builder(builder: (context) {
                      final user = User.fromJson(u);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(16), border: Border.all(color: Tx.border)),
                        child: Row(children: [
                          Avatar(user: user, size: 46, onTap: () => push(context, AdminUserScreen(userId: user.id))),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              NameLine(user: user),
                              Text(
                                '@${user.username} · ${plural(asInt(u['followers_count']), 'seguidor', 'seguidores')}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Tx.body(12.5, color: Tx.muted),
                              ),
                            ]),
                          ),
                          IconButton(
                            tooltip: tr('Quitar ancla'),
                            icon: Icon(CupertinoIcons.pin_slash_fill, color: Tx.danger, size: 20),
                            onPressed: () => _remove(u),
                          ),
                        ]),
                      );
                    }),
              ],
            ),
    );
  }
}