import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/routes.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import 'admin_deletions_screen.dart';

class AdminUserScreen extends StatefulWidget {
  const AdminUserScreen({super.key, required this.userId});
  final int userId;

  @override
  State<AdminUserScreen> createState() => _AdminUserScreenState();
}

class _AdminUserScreenState extends State<AdminUserScreen> {
  Json? _data;
  Object? _error;
  bool _busy = false;

  static const _restrictParts = {
    'messages': 'No enviar mensajes',
    'posts': 'No publicar',
    'stories': 'No subir stories',
    'comments': 'No comentar',
    'gifts': 'No enviar regalos',
    'profile': 'No cambiar el perfil',
    'communities': 'No unirse a grupos/comunidades',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('admin/users/${widget.userId}');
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

  Future<void> _run(Future<ApiResponse> Function() call) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await call();
      if (mounted) toast(context, asStr(res.map['message'], tr('Listo.')));
      await _load();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _warn() async {
    final reason = await prompt(context, tr('Advertir cuenta'), hint: tr('Motivo'), action: tr('Advertir'), maxLength: 255);
    if (reason == null) return;
    await _run(() => api.post('admin/users/${widget.userId}/warn', {'reason': reason}));
  }

  Future<void> _suspend() async {
    final duration = await prompt(context, tr('Duración de la suspensión'), hint: tr('Días (ej. 7) o 0 = indefinida'), action: tr('Siguiente'), maxLength: 5);
    if (duration == null || !mounted) return;
    final days = int.tryParse(duration.trim()) ?? 7;
    final reason = await prompt(context, tr('Suspender cuenta'), hint: tr('Motivo'), action: tr('Suspender'), maxLength: 255);
    if (reason == null || !mounted) return;
    await _run(() => api.post('admin/users/${widget.userId}/suspend', {'days': days, 'reason': reason}));
  }

  Future<void> _unsuspend() async {
    await _run(() => api.post('admin/users/${widget.userId}/unsuspend', {}));
  }

  Future<void> _restrict() async {
    final parts = <String>{};
    var unit = 'days';
    final amountCtrl = TextEditingController(text: '3');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setLocal) {
          return SheetFrame(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('Restringir cuenta'), style: Tx.display(20)),
              const SizedBox(height: 6),
              Text(tr('Elige qué no podrá hacer y por cuánto tiempo.'), style: Tx.body(13.5, color: Tx.muted)),
              const SizedBox(height: 12),
              for (final e in _restrictParts.entries)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: parts.contains(e.key),
                  title: Text(tr(e.value), style: Tx.body(14)),
                  onChanged: (v) => setLocal(() {
                    if (v == true) {
                      parts.add(e.key);
                    } else {
                      parts.remove(e.key);
                    }
                  }),
                ),
              const SizedBox(height: 8),
              Text(tr('Duración'), style: Tx.body(13, weight: FontWeight.w600)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: fieldDecoration(tr('Cantidad')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(12), border: Border.all(color: Tx.border)),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: unit,
                        isExpanded: true,
                        items: [
                          DropdownMenuItem(value: 'hours', child: Text(tr('Horas'))),
                          DropdownMenuItem(value: 'days', child: Text(tr('Días'))),
                        ],
                        onChanged: (v) => setLocal(() => unit = v ?? 'days'),
                      ),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: SoftButton(label: tr('Cancelar'), onPressed: () => Navigator.pop(ctx, false))),
                const SizedBox(width: 10),
                Expanded(child: GradientButton(label: tr('Continuar'), onPressed: () => Navigator.pop(ctx, true))),
              ]),
            ]),
          );
        });
      },
    );
    final amountText = amountCtrl.text;
    amountCtrl.dispose();
    if (ok != true) return;
    if (parts.isEmpty) {
      if (mounted) toast(context, tr('Elige al menos una restricción.'), error: true);
      return;
    }
    final amount = int.tryParse(amountText.trim()) ?? 0;
    final hours = unit == 'hours' ? amount : amount * 24;
    if (hours < 1) {
      if (mounted) toast(context, tr('Duración no válida.'), error: true);
      return;
    }
    if (!mounted) return;
    final reason = await prompt(context, tr('Motivo de la restricción'), hint: tr('Motivo'), action: tr('Restringir'), maxLength: 255);
    if (reason == null || !mounted) return;
    await _run(() => api.post('admin/users/${widget.userId}/restrict', {
          'hours': hours,
          'reason': reason,
          'parts': parts.toList(),
        }));
  }

  Future<void> _unrestrict() async {
    await _run(() => api.post('admin/users/${widget.userId}/unrestrict', {}));
  }

  Future<void> _addFollowers() async {
    final namesCtrl = TextEditingController();
    final countCtrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SheetFrame(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Agregar seguidores'), style: Tx.display(20)),
            const SizedBox(height: 6),
            Text(
              tr('Escribe las cuentas que la seguirán y/o cuántas cuentas activas al azar sumar.'),
              style: Tx.body(13.5, color: Tx.muted),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: namesCtrl,
              minLines: 1,
              maxLines: 3,
              autocorrect: false,
              style: Tx.body(15),
              decoration: fieldDecoration(tr('@usuarios separados por coma')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: countCtrl,
              keyboardType: TextInputType.number,
              style: Tx.body(15),
              decoration: fieldDecoration(tr('Cuentas al azar (máx. 1000)')),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: SoftButton(label: tr('Cancelar'), onPressed: () => Navigator.pop(ctx, false))),
              const SizedBox(width: 10),
              Expanded(child: GradientButton(label: tr('Agregar'), icon: CupertinoIcons.person_add_solid, onPressed: () => Navigator.pop(ctx, true))),
            ]),
          ]),
        ),
      ),
    );
    final names = namesCtrl.text.trim();
    final count = int.tryParse(countCtrl.text.trim()) ?? 0;
    namesCtrl.dispose();
    countCtrl.dispose();
    if (ok != true || !mounted) return;
    if (names.isEmpty && count <= 0) {
      toast(context, tr('Escribe al menos un @usuario o una cantidad de cuentas.'), error: true);
      return;
    }
    await _run(() => api.post('admin/users/${widget.userId}/followers', {
          if (names.isNotEmpty) 'usernames': names,
          if (count > 0) 'count': count,
        }));
  }

  Future<void> _toggleAnchor(bool anchored) async {
    if (!anchored &&
        !await confirm(
          context,
          tr('Anclar cuenta'),
          tr('Toda cuenta nueva seguirá automáticamente a esta cuenta al registrarse.'),
          action: tr('Anclar'),
        )) {
      return;
    }
    await _run(() => anchored ? api.delete('admin/users/${widget.userId}/anchor') : api.post('admin/users/${widget.userId}/anchor', {}));
  }

  Future<void> _role(String role) async {
    await _run(() => api.put('admin/users/${widget.userId}/role', {'role': role}));
  }

  Future<void> _scheduleDeletion() async {
    if (!await confirm(
      context,
      tr('Eliminar cuenta'),
      tr('La cuenta quedará oculta y sin sesiones. Se borrará por completo en 30 días; hasta entonces puede revisarse, restaurarse o apelarse.'),
      action: tr('Continuar'),
      destructive: true,
    )) {
      return;
    }
    if (!mounted) return;
    final reason = await prompt(context, tr('Motivo de la eliminación'), hint: tr('Motivo (la persona lo verá)'), action: tr('Eliminar'), maxLength: 255);
    if (reason == null || !mounted) return;
    await _run(() => api.post('admin/users/${widget.userId}/delete', {'reason': reason}));
  }

  Future<void> _restoreDeletion() async {
    if (!await confirm(context, tr('Restaurar cuenta'), tr('Se cancela la eliminación y la cuenta vuelve a estar disponible.'), action: tr('Restaurar'))) return;
    await _run(() => api.post('admin/users/${widget.userId}/restore', {}));
  }

  Future<void> _legalHold(bool on) async {
    if (!on) {
      await _run(() => api.delete('admin/users/${widget.userId}/legal-hold'));
      return;
    }
    final reason = await prompt(
      context,
      tr('Retención legal'),
      hint: tr('Orden judicial, expediente o motivo legal'),
      action: tr('Activar'),
      maxLength: 255,
      message: tr('Mientras esté activa, la cuenta no se borrará aunque venzan los 30 días.'),
    );
    if (reason == null || !mounted) return;
    await _run(() => api.post('admin/users/${widget.userId}/legal-hold', {'reason': reason}));
  }

  Future<void> _verifierCode() async {
    final purpose = await prompt(
      context,
      tr('Código de verificador'),
      hint: tr('Para qué se revisa (opcional)'),
      action: tr('Generar'),
      maxLength: 255,
      required: false,
      message: tr('Genera un código de un solo uso para que un verificador revise esta cuenta durante 2 horas.'),
    );
    if (purpose == null || !mounted) return;
    try {
      final res = await api.post('admin/users/${widget.userId}/review-code', {if (purpose.trim().isNotEmpty) 'purpose': purpose.trim()});
      if (mounted) await showVerifierCode(context, res.map);
      await _load();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _review(bool canReview) async {
    if (canReview) {
      push(context, DeletionReviewScreen(userId: widget.userId));
    } else {
      await redeemVerifierCode(context);
      if (mounted) await _load();
    }
  }

  Widget _deletionCard(Json raw) {
    final hold = asStrOrNull(raw['legal_hold_at']) != null;
    final days = deletionDaysLeft(raw);
    final reason = asStrOrNull(raw['deletion_reason']);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Tx.alpha(Tx.danger, .08),
        borderRadius: BorderRadius.circular(Tx.radiusLg),
        border: Border.all(color: Tx.alpha(Tx.danger, .3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(CupertinoIcons.person_crop_circle_badge_minus, color: Tx.danger, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('En fase de eliminación'), style: Tx.body(15, weight: FontWeight.w700, color: Tx.danger))),
        ]),
        const SizedBox(height: 6),
        Text(deletionSourceLabel(asStr(raw['deletion_source'])), style: Tx.body(13, color: Tx.muted)),
        Text(
          tr('Se borra por completo el {date} ({n} días).', {'date': fullDate(asDate(raw['deletion_purge_at'])), 'n': days}),
          style: Tx.body(13, color: Tx.muted),
        ),
        if (reason != null && reason.isNotEmpty) Text(tr('Motivo: {reason}', {'reason': reason}), style: Tx.body(13, color: Tx.muted)),
        if (hold) ...[
          const SizedBox(height: 8),
          Row(children: [
            Icon(CupertinoIcons.hand_raised_fill, color: Tx.warning, size: 16),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                tr('Retención legal: {reason}', {'reason': asStr(raw['legal_hold_reason'])}),
                style: Tx.body(13, weight: FontWeight.w600, color: Tx.warning),
              ),
            ),
          ]),
        ],
      ]),
    );
  }

  Future<void> _verified(bool on) async {
    await _run(() => on ? api.post('admin/users/${widget.userId}/verification', {}) : api.delete('admin/users/${widget.userId}/verification'));
  }

  Widget _actionCard({
    required IconData icon,
    required Color color,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _busy ? null : onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Tx.surface1,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Tx.border),
          ),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: Tx.alpha(color, .14), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: Tx.body(15.5, weight: FontWeight.w700, color: color)),
                const SizedBox(height: 2),
                Text(subtitle, style: Tx.body(12.5, color: Tx.muted)),
              ]),
            ),
            Icon(CupertinoIcons.chevron_right, size: 16, color: Tx.subtle),
          ]),
        ),
      ),
    );
  }

  static List<String> _restrictionParts(Object? raw) {
    Object? value = raw;
    if (value is String && value.isNotEmpty) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return const [];
      }
    }
    return value is List ? [for (final p in value) '$p'] : const [];
  }

  Widget _stat(String value, String label) => Expanded(
        child: Column(children: [
          Text(value, style: Tx.display(17, weight: FontWeight.w700)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12, color: Tx.muted)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final me = context.watch<AppState>().me;
    if (data == null) {
      return Scaffold(appBar: GlassBar(title: tr('Usuario')), body: _error != null ? ErrorState(error: _error!, onRetry: _load) : const Loading());
    }
    final raw = asMap(data['user']);
    final user = User.fromJson(raw);
    final canAct = asBool(data['can_act']);
    final isSelf = asBool(data['is_self']);
    final warnings = data['warnings'] is List ? asList(data['warnings'], (j) => j) : const <Json>[];
    final restrictedDate = asDate(raw['restricted_until']);
    final restrictedUntil = restrictedDate != null && restrictedDate.isAfter(DateTime.now()) ? fullDate(restrictedDate) : null;
    final restrictionReason = asStrOrNull(raw['restriction_reason']);
    final restrictionParts = _restrictionParts(raw['restriction_parts']);
    final status = asStr(raw['status']);
    final pendingDeletion = status == 'pending_deletion';
    final canReview = asBool(data['can_review']);
    final isAdmin = me?.isAdmin ?? false;
    final statusLabel = switch (status) {
      'active' => tr('Activa'),
      'suspended' => tr('Suspendida'),
      'deactivated' => tr('Desactivada'),
      'pending_deletion' => tr('En eliminación'),
      _ => tr(status),
    };

    return Scaffold(
      appBar: GlassBar(title: '@${user.username}'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Tx.surface1,
              borderRadius: BorderRadius.circular(Tx.radiusLg),
              border: Border.all(color: Tx.border),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                height: 96,
                child: (user.coverUrl ?? '').isNotEmpty
                    ? NetImage(user.coverUrl, height: 96)
                    : DecoratedBox(decoration: BoxDecoration(gradient: Tx.brandSoft)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Transform.translate(
                    offset: const Offset(0, -36),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(color: Tx.surface1, shape: BoxShape.circle),
                      child: Avatar(user: user, size: 78, onTap: () => openProfile(context, user.username)),
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(0, -26),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      NameLine(user: user, size: 21, weight: FontWeight.w700),
                      Text('@${user.username}', style: Tx.body(14, color: Tx.accent)),
                      const SizedBox(height: 4),
                      Text(
                        [
                          statusLabel,
                          if (asStr(raw['role']) == 'admin') tr('Administrador'),
                          if (asStr(raw['role']) == 'moderator') tr('Moderador'),
                          if (asBool(raw['is_private'])) tr('Privada'),
                        ].join(' · '),
                        style: Tx.body(13, color: Tx.muted),
                      ),
                      if (asStr(raw['email']).isNotEmpty)
                        Text(asStr(raw['email']), style: Tx.body(12.5, color: Tx.subtle)),
                      if (asDate(raw['created_at']) != null)
                        Text(tr('Se unió el {date}', {'date': fullDate(asDate(raw['created_at']))}), style: Tx.body(12.5, color: Tx.subtle)),
                    ]),
                  ),
                  Transform.translate(
                    offset: const Offset(0, -12),
                    child: Row(children: [
                      _stat(compact(asInt(raw['posts_count'])), tr('Publicaciones')),
                      _stat(compact(asInt(raw['followers_count'])), tr('Seguidores')),
                      _stat(compact(asInt(raw['following_count'])), tr('Siguiendo')),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
          if (pendingDeletion) ...[
            _deletionCard(raw),
            SectionTitle(tr('Eliminación'), padding: const EdgeInsets.fromLTRB(4, 22, 4, 10)),
            _actionCard(
              icon: CupertinoIcons.lock_shield_fill,
              color: Tx.accent,
              label: canReview ? tr('Revisar cuenta') : tr('Entrar como verificador'),
              subtitle: canReview ? tr('Acceso de verificador activo') : tr('Con un código de verificador'),
              onTap: () => _review(canReview),
            ),
            const SizedBox(height: 10),
            _actionCard(
              icon: CupertinoIcons.number_square_fill,
              color: Tx.blue400,
              label: tr('Generar código de verificador'),
              subtitle: tr('Un solo uso · vale 24 horas'),
              onTap: _verifierCode,
            ),
            if (canAct && !isSelf) ...[
              const SizedBox(height: 10),
              _actionCard(
                icon: CupertinoIcons.arrow_uturn_left_circle_fill,
                color: Tx.success,
                label: tr('Restaurar cuenta'),
                subtitle: tr('Cancela la eliminación'),
                onTap: _restoreDeletion,
              ),
            ],
          ],
          if (isAdmin && !isSelf && (pendingDeletion || asStrOrNull(raw['legal_hold_at']) != null)) ...[
            const SizedBox(height: 10),
            _actionCard(
              icon: CupertinoIcons.hand_raised_fill,
              color: Tx.warning,
              label: asStrOrNull(raw['legal_hold_at']) != null ? tr('Quitar retención legal') : tr('Retención legal'),
              subtitle: tr('Orden judicial u obligación legal: impide el borrado'),
              onTap: () => _legalHold(asStrOrNull(raw['legal_hold_at']) == null),
            ),
          ],
          if (restrictedUntil != null) ...[
            const SizedBox(height: 12),
            Panel(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Restricción activa'), style: Tx.body(15, weight: FontWeight.w700, color: Tx.warning)),
                const SizedBox(height: 4),
                Text(tr('Hasta: {until}', {'until': restrictedUntil}), style: Tx.body(13, color: Tx.muted)),
                if (restrictionReason != null && restrictionReason.isNotEmpty)
                  Text(tr('Motivo: {reason}', {'reason': restrictionReason}), style: Tx.body(13, color: Tx.muted)),
                if (restrictionParts.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final p in restrictionParts)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: Tx.alpha(Tx.warning, .14), borderRadius: BorderRadius.circular(Tx.radiusSm)),
                        child: Text(tr(_restrictParts[p] ?? p), style: Tx.body(12, weight: FontWeight.w600, color: Tx.warning)),
                      ),
                  ]),
                ],
              ]),
            ),
          ],
          if (canAct && !isSelf && !pendingDeletion) ...[
            SectionTitle(tr('Moderación'), padding: const EdgeInsets.fromLTRB(4, 22, 4, 10)),
            if (_busy) const Padding(padding: EdgeInsets.all(12), child: Center(child: CupertinoActivityIndicator())),
            if (status == 'suspended')
              _actionCard(
                icon: CupertinoIcons.arrow_uturn_left_circle_fill,
                color: Tx.success,
                label: tr('Levantar suspensión'),
                subtitle: tr('La cuenta podrá volver a entrar'),
                onTap: _unsuspend,
              )
            else
              _actionCard(
                icon: CupertinoIcons.pause_circle_fill,
                color: Tx.danger,
                label: tr('Suspender'),
                subtitle: tr('Por días o de forma indefinida'),
                onTap: _suspend,
              ),
            const SizedBox(height: 10),
            _actionCard(
              icon: CupertinoIcons.exclamationmark_triangle_fill,
              color: Tx.warning,
              label: tr('Advertir'),
              subtitle: tr('Suma una advertencia al historial'),
              onTap: _warn,
            ),
            const SizedBox(height: 10),
            _actionCard(
              icon: CupertinoIcons.lock_fill,
              color: const Color(0xFFD4A017),
              label: tr('Restringir (parcial)'),
              subtitle: tr('Bloquea partes concretas por horas o días'),
              onTap: _restrict,
            ),
            if (restrictedUntil != null) ...[
              const SizedBox(height: 10),
              _actionCard(
                icon: CupertinoIcons.lock_open_fill,
                color: Tx.success,
                label: tr('Quitar restricción'),
                subtitle: tr('Restaura todas las funciones'),
                onTap: _unrestrict,
              ),
            ],
            const SizedBox(height: 10),
            _actionCard(
              icon: CupertinoIcons.person_crop_circle_badge_minus,
              color: Tx.danger,
              label: tr('Eliminar cuenta'),
              subtitle: tr('Se borra por completo a los 30 días'),
              onTap: _scheduleDeletion,
            ),
            if (me?.isAdmin ?? false) ...[
              const SizedBox(height: 10),
              _actionCard(
                icon: CupertinoIcons.person_crop_circle_badge_checkmark,
                color: Tx.accentSoft,
                label: tr('Cambiar rol'),
                subtitle: tr('Usuario, moderador o administrador'),
                onTap: () => actionSheet(context, [
                  SheetAction(tr('Usuario'), CupertinoIcons.person, () => _role('user')),
                  SheetAction(tr('Moderador'), CupertinoIcons.shield_lefthalf_fill, () => _role('moderator')),
                  SheetAction(tr('Administrador'), CupertinoIcons.shield_fill, () => _role('admin')),
                ], title: tr('Cambiar rol')),
              ),
              const SizedBox(height: 10),
              _actionCard(
                icon: CupertinoIcons.checkmark_seal_fill,
                color: Tx.blue400,
                label: asBool(raw['is_verified']) ? tr('Quitar verificado') : tr('Dar verificado'),
                subtitle: tr('Insignia junto al nombre'),
                onTap: () => _verified(!asBool(raw['is_verified'])),
              ),
            ],
          ],
          if (isAdmin && status == 'active') ...[
            SectionTitle(tr('Seguidores'), padding: const EdgeInsets.fromLTRB(4, 22, 4, 10)),
            _actionCard(
              icon: CupertinoIcons.person_2_fill,
              color: Tx.accent,
              label: tr('Agregar seguidores'),
              subtitle: tr('Por @usuario o cuentas activas al azar'),
              onTap: _addFollowers,
            ),
            const SizedBox(height: 10),
            _actionCard(
              icon: CupertinoIcons.pin_fill,
              color: asBool(data['is_anchored']) ? Tx.success : Tx.blue400,
              label: asBool(data['is_anchored']) ? tr('Quitar ancla') : tr('Anclar cuenta'),
              subtitle: asBool(data['is_anchored'])
                  ? tr('Anclada: las cuentas nuevas la siguen al registrarse')
                  : tr('Las cuentas nuevas la seguirán al registrarse'),
              onTap: () => _toggleAnchor(asBool(data['is_anchored'])),
            ),
          ],
          if (warnings.isNotEmpty) ...[
            SectionTitle(tr('Advertencias'), padding: const EdgeInsets.fromLTRB(0, 24, 0, 10)),
            for (final w in warnings)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(asStr(w['reason']), style: Tx.body(14)),
                subtitle: Text(timeAgo(asDate(w['created_at'])), style: Tx.body(12, color: Tx.subtle)),
              ),
          ],
        ],
      ),
    );
  }
}
