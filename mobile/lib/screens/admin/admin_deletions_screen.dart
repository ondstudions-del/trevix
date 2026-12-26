import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/paged.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_text.dart';
import '../../widgets/paged_view.dart';
import '../../widgets/tx_refresh.dart';
import 'admin_appeals_screen.dart';
import 'admin_user_screen.dart';

/// Días que faltan para el borrado definitivo.
int deletionDaysLeft(Json user) {
  final at = asDate(user['deletion_purge_at']);
  if (at == null) return 0;
  final hours = at.difference(DateTime.now()).inHours;
  return hours <= 0 ? 0 : (hours / 24).ceil();
}

String deletionSourceLabel(String source) => switch (source) {
      'self' => tr('La persona eliminó su cuenta'),
      'staff' => tr('Eliminada por el equipo'),
      'system' => tr('Eliminada por el sistema'),
      _ => tr('Eliminación de cuenta'),
    };

/// El verificador escribe el código que le dio un administrador o moderador y entra a la revisión.
Future<void> redeemVerifierCode(BuildContext context) async {
  final code = await prompt(
    context,
    tr('Entrar como verificador'),
    hint: 'XXXX-XXXX-XXXX',
    action: tr('Entrar'),
    maxLength: 20,
    message: tr('Escribe el código que te entregó el equipo. Da acceso de solo lectura durante 2 horas y queda registrado.'),
  );
  if (code == null || !context.mounted) return;
  try {
    final res = await api.post('admin/review/redeem', {'code': code.trim()});
    if (!context.mounted) return;
    toast(context, asStr(res.map['message'], tr('Acceso de verificador activo.')));
    push(context, DeletionReviewScreen(userId: asInt(res.map['user_id'])));
  } catch (e) {
    if (context.mounted) toastError(context, e);
  }
}

/// Muestra una sola vez el código de verificador recién generado.
Future<void> showVerifierCode(BuildContext context, Json data) {
  final code = asStr(data['code']);
  return showCupertinoDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => CupertinoTheme(
      data: CupertinoThemeData(brightness: Tx.palette.brightness),
      child: CupertinoAlertDialog(
        title: Text(tr('Código de verificador')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 10),
          SelectableText(code, textAlign: TextAlign.center, style: Tx.display(24, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(asStr(data['message']), style: Tx.body(13, color: Tx.muted), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(tr('Solo se muestra esta vez.'), style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.warning), textAlign: TextAlign.center),
        ]),
        actions: [
          CupertinoDialogAction(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              Navigator.pop(ctx);
              toast(context, tr('Código copiado.'));
            },
            child: Text(tr('Copiar')),
          ),
          CupertinoDialogAction(isDefaultAction: true, onPressed: () => Navigator.pop(ctx), child: Text(tr('Listo'))),
        ],
      ),
    ),
  );
}

/// Cuentas en fase de eliminación: cuántos días les quedan, quién las eliminó y si tienen retención legal.
class AdminDeletionsScreen extends StatefulWidget {
  const AdminDeletionsScreen({super.key});

  @override
  State<AdminDeletionsScreen> createState() => _AdminDeletionsScreenState();
}

class _AdminDeletionsScreenState extends State<AdminDeletionsScreen> {
  String _filter = 'all';
  late Paged<Json> _list = _make();

  Paged<Json> _make() => Paged<Json>('admin/deletions', (j) => j, query: {'filter': _filter});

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GlassBar(
        title: tr('Cuentas en eliminación'),
        actions: [
          IconButton(
            tooltip: tr('Entrar como verificador'),
            onPressed: () => redeemVerifierCode(context),
            icon: Icon(CupertinoIcons.lock_shield, color: Tx.accent),
          ),
        ],
      ),
      body: PagedView<Json>(
        paged: _list,
        header: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Text(
                tr('Las cuentas quedan ocultas 30 días antes de borrarse por completo. En ese plazo pueden revisarse con un código de verificador, restaurarse o retenerse por una orden legal.'),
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
                  PillChip(label: tr('Todas'), selected: _filter == 'all', onTap: () {
                    _filter = 'all';
                    _reload();
                  }),
                  const SizedBox(width: 8),
                  PillChip(label: tr('Retención legal'), selected: _filter == 'hold', onTap: () {
                    _filter = 'hold';
                    _reload();
                  }),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
        empty: EmptyState(icon: CupertinoIcons.checkmark_shield, title: tr('No hay cuentas en eliminación')),
        itemBuilder: (context, u, _) {
          final days = deletionDaysLeft(u);
          final hold = asStrOrNull(u['legal_hold_at']) != null;
          final appeals = asInt(u['pending_appeals']);
          final by = asStrOrNull(u['deleted_by_username']);
          return AdminQueueCard(
            leading: Avatar(user: User.fromJson(u), size: 44),
            title: '@${asStr(u['username'])}',
            subtitle: hold
                ? tr('Retención legal: no se borrará')
                : (days == 0 ? tr('Se borra en las próximas horas') : (days == 1 ? tr('Se borra en 1 día') : tr('Se borra en {n} días', {'n': days}))),
            meta: [
              deletionSourceLabel(asStr(u['deletion_source'])),
              if (by != null) '@$by',
              if (appeals > 0) (appeals == 1 ? tr('1 apelación pendiente') : tr('{n} apelaciones pendientes', {'n': appeals})),
            ].join(' · '),
            body: asStrOrNull(u['deletion_reason']),
            onTap: () async {
              await push(context, AdminUserScreen(userId: asInt(u['id'])));
              if (mounted) _reload();
            },
          );
        },
      ),
    );
  }
}

/// Revisión de solo lectura de una cuenta en fase de eliminación (con un código de verificador vigente).
class DeletionReviewScreen extends StatefulWidget {
  const DeletionReviewScreen({super.key, required this.userId});
  final int userId;

  @override
  State<DeletionReviewScreen> createState() => _DeletionReviewScreenState();
}

class _DeletionReviewScreenState extends State<DeletionReviewScreen> {
  Json? _data;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('admin/users/${widget.userId}/review');
      if (mounted) {
        setState(() {
          _data = res.map;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Widget _stat(String label, int value, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(Tx.radiusMd)),
        child: Column(children: [
          Icon(icon, size: 18, color: Tx.accent),
          const SizedBox(height: 6),
          Text(compact(value), style: Tx.display(18, weight: FontWeight.w700)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(11.5, color: Tx.muted)),
        ]),
      ),
    );
  }

  Widget _row({required String title, String? subtitle, String? trailing, IconData? icon, Color? iconColor}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(Tx.radiusMd), border: Border.all(color: Tx.border)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (icon != null) ...[Icon(icon, size: 18, color: iconColor ?? Tx.muted), const SizedBox(width: 10)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Tx.body(14)),
            if (subtitle != null && subtitle.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(subtitle, style: Tx.body(12, color: Tx.subtle)),
            ],
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), Text(trailing, style: Tx.body(12, color: Tx.muted))],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      return Scaffold(
        appBar: GlassBar(title: tr('Revisión de verificador')),
        body: _error != null ? ErrorState(error: _error!, onRetry: _load) : const Loading(),
      );
    }
    final raw = asMap(data['user']);
    final user = User.fromJson(raw);
    final counts = asMap(data['counts']);
    final groups = asList(data['groups'], (j) => j);
    final communities = asList(data['communities'], (j) => j);
    final messages = asList(data['messages'], (j) => j);
    final posts = asList(data['posts'], (j) => j);
    final warnings = asList(data['warnings'], (j) => j);
    final access = asList(data['access_log'], (j) => j);
    final hold = asStrOrNull(raw['legal_hold_at']) != null;
    final days = deletionDaysLeft(raw);

    return Scaffold(
      appBar: GlassBar(title: tr('Revisión de verificador')),
      body: TxRefresh(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
          children: [
            Panel(
              child: Row(children: [
                Avatar(user: user, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    EmojiText(user.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.display(19)),
                    Text('@${user.username}', style: Tx.body(13.5, color: Tx.accent)),
                    const SizedBox(height: 4),
                    Text(asStr(raw['email']), style: Tx.body(12.5, color: Tx.muted)),
                    Text(
                      tr('Cuenta creada: {date}', {'date': fullDate(asDate(raw['created_at']))}),
                      style: Tx.body(12, color: Tx.subtle),
                    ),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Tx.alpha(hold ? Tx.warning : Tx.danger, .1),
                borderRadius: BorderRadius.circular(Tx.radiusMd),
                border: Border.all(color: Tx.alpha(hold ? Tx.warning : Tx.danger, .35)),
              ),
              child: Row(children: [
                Icon(hold ? CupertinoIcons.hand_raised_fill : CupertinoIcons.timer, color: hold ? Tx.warning : Tx.danger, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hold
                        ? tr('Retención legal activa: {reason}', {'reason': asStr(raw['legal_hold_reason'])})
                        : tr('Se borra por completo el {date} ({n} días).', {'date': fullDate(asDate(raw['deletion_purge_at'])), 'n': days}),
                    style: Tx.body(13),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              _stat(tr('Publicaciones'), asInt(counts['posts']), CupertinoIcons.square_grid_2x2),
              const SizedBox(width: 8),
              _stat(tr('Mensajes'), asInt(counts['messages']), CupertinoIcons.chat_bubble_2),
              const SizedBox(width: 8),
              _stat(tr('Grupos'), asInt(counts['groups_count']), CupertinoIcons.person_3),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              _stat(tr('Comentarios'), asInt(counts['comments']), CupertinoIcons.text_bubble),
              const SizedBox(width: 8),
              _stat(tr('Cifrados'), asInt(counts['encrypted_messages']), CupertinoIcons.lock),
              const SizedBox(width: 8),
              _stat(tr('Reportes'), asInt(data['reports']), CupertinoIcons.flag),
            ]),
            if (asInt(counts['encrypted_messages']) > 0) ...[
              const SizedBox(height: 10),
              Text(
                tr('Los mensajes cifrados de extremo a extremo no se pueden leer desde el servidor: solo se ve que existen, con quién y cuándo.'),
                style: Tx.body(12, color: Tx.subtle),
              ),
            ],
            SectionTitle(tr('Grupos'), padding: const EdgeInsets.fromLTRB(2, 22, 2, 10)),
            if (groups.isEmpty) Text(tr('No participa en grupos.'), style: Tx.body(13, color: Tx.muted)),
            for (final g in groups)
              _row(
                icon: CupertinoIcons.person_3_fill,
                iconColor: asBool(g['is_creator']) ? Tx.warning : Tx.muted,
                title: asStr(g['title'], tr('Grupo sin nombre')),
                subtitle: [
                  tr('Rol: {role}', {'role': asStr(g['role'])}),
                  tr('{n} miembros', {'n': asInt(g['members'])}),
                  if (asBool(g['is_creator'])) tr('Lo creó'),
                  if (asBool(g['e2ee'])) tr('Cifrado'),
                  if (asStrOrNull(g['left_at']) != null) tr('Salió'),
                ].join(' · '),
              ),
            if (communities.isNotEmpty) ...[
              SectionTitle(tr('Comunidades'), padding: const EdgeInsets.fromLTRB(2, 22, 2, 10)),
              for (final c in communities)
                _row(
                  icon: CupertinoIcons.globe,
                  title: asStr(c['name']),
                  subtitle: '${tr('Rol: {role}', {'role': asStr(c['role'])})} · ${tr('{n} miembros', {'n': asInt(c['members_count'])})}',
                ),
            ],
            SectionTitle(tr('Mensajes enviados'), padding: const EdgeInsets.fromLTRB(2, 22, 2, 10)),
            if (messages.isEmpty) Text(tr('No envió mensajes.'), style: Tx.body(13, color: Tx.muted)),
            for (final m in messages)
              _row(
                icon: asBool(m['encrypted']) ? CupertinoIcons.lock_fill : CupertinoIcons.chat_bubble_text,
                iconColor: asBool(m['encrypted']) ? Tx.subtle : Tx.accent,
                title: asBool(m['encrypted'])
                    ? tr('Mensaje cifrado')
                    : (asStr(m['body']).isNotEmpty ? asStr(m['body']) : (asStrOrNull(m['media_mime']) != null ? tr('Archivo: {type}', {'type': asStr(m['media_mime'])}) : tr('Mensaje sin texto'))),
                subtitle: [
                  asStr(m['conversation_type']) == 'group'
                      ? tr('Grupo: {name}', {'name': asStr(m['conversation_title'], tr('Grupo sin nombre'))})
                      : tr('Chat con @{username}', {'username': asStr(m['other_username'], '?')}),
                  if (asStrOrNull(m['deleted_at']) != null) tr('Borrado'),
                ].join(' · '),
                trailing: timeAgo(asDate(m['created_at'])),
              ),
            SectionTitle(tr('Publicaciones'), padding: const EdgeInsets.fromLTRB(2, 22, 2, 10)),
            if (posts.isEmpty) Text(tr('No tiene publicaciones.'), style: Tx.body(13, color: Tx.muted)),
            for (final p in posts)
              _row(
                icon: CupertinoIcons.doc_text,
                title: asStr(p['body']).isNotEmpty ? asStr(p['body']) : tr('Publicación sin texto'),
                subtitle: [
                  if (asInt(p['media_count']) > 0) tr('{n} archivos', {'n': asInt(p['media_count'])}),
                  asStr(p['status']),
                ].join(' · '),
                trailing: timeAgo(asDate(p['created_at'])),
              ),
            if (warnings.isNotEmpty) ...[
              SectionTitle(tr('Advertencias'), padding: const EdgeInsets.fromLTRB(2, 22, 2, 10)),
              for (final w in warnings)
                _row(icon: CupertinoIcons.exclamationmark_triangle, iconColor: Tx.warning, title: asStr(w['reason']), trailing: timeAgo(asDate(w['created_at']))),
            ],
            SectionTitle(tr('Registro de accesos'), padding: const EdgeInsets.fromLTRB(2, 22, 2, 10)),
            for (final a in access)
              _row(
                icon: CupertinoIcons.lock_shield,
                title: asStrOrNull(a['used_by_username']) != null
                    ? tr('@{username} revisó la cuenta', {'username': asStr(a['used_by_username'])})
                    : tr('Código sin usar'),
                subtitle: [
                  tr('Código de @{username}', {'username': asStr(a['created_by_username'], '?')}),
                  if (asStr(a['purpose']).isNotEmpty) asStr(a['purpose']),
                ].join(' · '),
                trailing: timeAgo(asDate(a['used_at'] ?? a['created_at'])),
              ),
            const SizedBox(height: 18),
            SoftButton(
              label: tr('Ver apelaciones'),
              icon: CupertinoIcons.doc_text,
              expand: true,
              height: 44,
              onPressed: () => push(context, const AdminAppealsScreen()),
            ),
          ],
        ),
      ),
    );
  }
}
