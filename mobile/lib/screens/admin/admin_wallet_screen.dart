import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/routes.dart';
import '../../core/paged.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/paged_view.dart';

/// Monedero (admin): solicitudes de colaborador; el resto del panel económico sigue en la web.
class AdminWalletScreen extends StatefulWidget {
  const AdminWalletScreen({super.key});

  @override
  State<AdminWalletScreen> createState() => _AdminWalletScreenState();
}

class _AdminWalletScreenState extends State<AdminWalletScreen> {
  final Set<int> _busy = {};
  late final Paged<Json> _apps = Paged<Json>('admin/collaborator-applications', (j) => j);

  @override
  void dispose() {
    _apps.dispose();
    super.dispose();
  }

  Future<void> _review(Json app, bool approve) async {
    final id = asInt(app['id']);
    String? note;
    if (!approve) {
      note = await prompt(
        context,
        tr('Rechazar solicitud'),
        hint: tr('Motivo (opcional)'),
        action: tr('Rechazar'),
        required: false,
        maxLength: 255,
      );
      if (note == null || !mounted) return;
    } else {
      final ok = await showCupertinoDialog<bool>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(tr('Aceptar colaborador')),
          content: Text(
            tr('La cuenta podrá vender suscripción. El verificado se otorga solo si no hay restricciones.'),
            style: Tx.body(14),
          ),
          actions: [
            CupertinoDialogAction(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancelar'))),
            CupertinoDialogAction(isDefaultAction: true, onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Aceptar'))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _busy.add(id));
    try {
      final path = approve ? 'admin/collaborator-applications/$id/approve' : 'admin/collaborator-applications/$id/reject';
      final body = <String, dynamic>{};
      if (note != null && note.trim().isNotEmpty) body['note'] = note.trim();
      final res = await api.post(path, body);
      if (!mounted) return;
      toast(context, asStr(res.map['message'], tr('Listo.')));
      _apps.remove((x) => asInt(x['id']) == id);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _busy.remove(id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GlassBar(
        title: tr('Monedero'),
        actions: [
          IconButton(
            tooltip: tr('Retiros y saldo'),
            onPressed: () => openInApp(context, AppConfig.web('admin/wallet.php')),
            icon: Icon(CupertinoIcons.globe, color: Tx.text),
          ),
        ],
      ),
      body: PagedView<Json>(
        paged: _apps,
        header: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('Solicitudes de colaborador'), style: Tx.display(17)),
                    const SizedBox(height: 6),
                    Text(
                      tr('Aprueba cuentas para el plan de suscripción. Retiros PayPal y regalos se gestionan en el panel web.'),
                      style: Tx.body(13.5, color: Tx.muted),
                    ),
                    const SizedBox(height: 12),
                    SoftButton(
                      label: tr('Abrir monedero web'),
                      icon: CupertinoIcons.money_dollar_circle,
                      onPressed: () => openInApp(context, AppConfig.web('admin/wallet.php')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        empty: EmptyState(
          icon: CupertinoIcons.checkmark_seal,
          title: tr('Sin solicitudes pendientes'),
          message: tr('Cuando alguien pida ser colaborador aparecerá aquí.'),
        ),
        itemBuilder: (context, app, _) {
          final id = asInt(app['id']);
          final user = User.fromJson(asMap(app['user']));
          return Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(18), border: Border.all(color: Tx.border)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Avatar(user: user, size: 44, onTap: () => openProfile(context, user.username)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          NameLine(user: user),
                          Text(
                            '${compact(user.followersCount)} ${tr('seguidores')} · ${timeAgo(asDate(app['created_at']))}',
                            style: Tx.body(12.5, color: Tx.subtle),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (asStrOrNull(app['note']) != null && asStr(app['note']).trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(asStr(app['note']).trim(), style: Tx.body(13.5, color: Tx.muted)),
                ],
                const SizedBox(height: 12),
                if (_busy.contains(id))
                  const Center(child: CupertinoActivityIndicator())
                else
                  Row(
                    children: [
                      Expanded(
                        child: SoftButton(
                          label: tr('Rechazar'),
                          icon: CupertinoIcons.xmark,
                          color: Tx.danger,
                          onPressed: () => _review(app, false),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GradientButton(
                          label: tr('Aceptar'),
                          icon: CupertinoIcons.checkmark_alt,
                          height: 44,
                          onPressed: () => _review(app, true),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}