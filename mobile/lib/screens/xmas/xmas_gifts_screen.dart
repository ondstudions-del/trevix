import 'package:flutter/cupertino.dart';
import '../../widgets/tx_refresh.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/xmas.dart';
import '../../widgets/common.dart';
import 'xmas_tree_screen.dart';
import 'xmas_widgets.dart';

/// Mis regalos de Navidad: recibidos (secretos hasta la apertura), enviados y recuerdos de cada temporada.
class XmasGiftsScreen extends StatefulWidget {
  const XmasGiftsScreen({super.key, this.tab = 'received'});

  final String tab;

  @override
  State<XmasGiftsScreen> createState() => _XmasGiftsScreenState();
}

class _XmasGiftsScreenState extends State<XmasGiftsScreen> {
  late String _tab = widget.tab;
  XmasSeason? _season;
  final Map<String, List<Object>> _items = {};
  final Map<String, int?> _next = {};
  final Map<String, Object?> _errors = {};
  final Set<String> _loading = {};

  @override
  void initState() {
    super.initState();
    _loadSeason();
    _load(_tab);
  }

  Future<void> _loadSeason() async {
    try {
      final s = await XmasApi.season(fresh: true);
      if (mounted) setState(() => _season = s);
    } catch (_) {}
  }

  Future<void> _load(String tab, {bool more = false}) async {
    if (_loading.contains(tab)) return;
    setState(() {
      _loading.add(tab);
      _errors[tab] = null;
    });
    try {
      final before = more ? _next[tab] : null;
      List<Object> page;
      int? next;
      switch (tab) {
        case 'sent':
          final r = await XmasApi.sent(before: before);
          page = r.$1;
          next = r.$2;
        case 'memories':
          page = await XmasApi.memories();
          next = null;
        default:
          final r = await XmasApi.received(before: before);
          page = r.$1;
          next = r.$2;
      }
      if (!mounted) return;
      setState(() {
        _items[tab] = [if (more) ...?_items[tab], ...page];
        _next[tab] = next;
      });
    } catch (e) {
      if (mounted) setState(() => _errors[tab] = e);
    } finally {
      if (mounted) setState(() => _loading.remove(tab));
    }
  }

  void _select(String tab) {
    setState(() => _tab = tab);
    if (_items[tab] == null) _load(tab);
  }

  Future<void> _refresh() async {
    _items.remove(_tab);
    await Future.wait([_loadSeason(), _load(_tab)]);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items[_tab];
    final err = _errors[_tab];
    return Scaffold(
      appBar: GlassBar(title: tr('Regalos de Navidad')),
      body: TxRefresh(
        onRefresh: _refresh,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 60), children: [
          _header(),
          const SizedBox(height: 14),
          Wrap(spacing: 8, children: [
            PillChip(label: tr('Recibidos'), selected: _tab == 'received', onTap: () => _select('received')),
            PillChip(label: tr('Enviados'), selected: _tab == 'sent', onTap: () => _select('sent')),
            PillChip(label: tr('Recuerdos'), selected: _tab == 'memories', onTap: () => _select('memories')),
          ]),
          const SizedBox(height: 12),
          if (items == null && err != null)
            ErrorState(error: err, onRetry: () => _load(_tab))
          else if (items == null)
            const Loading()
          else if (items.isEmpty)
            EmptyState(
              icon: CupertinoIcons.gift,
              title: switch (_tab) {
                'sent' => tr('Aún no has dejado regalos'),
                'memories' => tr('Aún no tienes recuerdos navideños'),
                _ => tr('Aún no tienes regalos'),
              },
              message: _tab == 'received' ? tr('Comparte tu árbol para que tus amigos te dejen regalos.') : null,
            )
          else ...[
            for (final it in items)
              if (it is XmasGift) _giftTile(it) else if (it is XmasMemory) _memoryTile(it),
            if (_next[_tab] != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SoftButton(label: tr('Ver más'), loading: _loading.contains(_tab), expand: true, onPressed: () => _load(_tab, more: true)),
              ),
          ],
        ]),
      ),
    );
  }

  Widget _header() {
    final s = _season;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Tx.radiusLg),
        gradient: xmasPineGradient,
        border: Border.all(color: Tx.alpha(xmasGold, .4)),
      ),
      child: TxDark.scope(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const XmasTreeMark(size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('REGALOS DE NAVIDAD${(s?.year ?? 0) > 0 ? ' ${s!.year}' : ''}', style: TxDark.display(17, weight: FontWeight.w800, color: xmasGold)),
                if (s != null) Text(s.statusLabel, style: TxDark.body(12.5, color: TxDark.muted)),
              ]),
            ),
          ]),
          if (s != null && s.isActive) ...[
            const SizedBox(height: 12),
            XmasCountdown(season: s, compact: true),
          ],
          if (s != null && s.isOpening) ...[
            const SizedBox(height: 10),
            Text(tr('¡Es hora de abrir tus regalos!'), textAlign: TextAlign.center, style: TxDark.display(15, weight: FontWeight.w800)),
          ],
          if (s != null && (s.myTreeId != null || s.isActive)) ...[
            const SizedBox(height: 12),
            XmasButton(
              label: s.myTreeId != null ? (s.isOpening ? tr('Abrir mis regalos') : tr('Ir a mi árbol')) : tr('Crear mi árbol de Navidad'),
              height: 44,
              onPressed: () => openXmasTree(context).then((_) => _refresh()),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _giftTile(XmasGift g) {
    final s = _season ?? const XmasSeason();
    final sent = _tab == 'sent';
    final canOpen = !sent && g.isPending && s.canOpen;
    final String title;
    final String subtitle;
    if (sent) {
      title = tr('Para {name}', {'name': g.recipient?.displayName ?? ''});
      subtitle = '${g.price?.formatted ?? ''} · ${g.statusLabel.isNotEmpty ? g.statusLabel : g.status}';
    } else if (g.isPending) {
      title = tr('Regalo secreto');
      subtitle = s.canOpen ? tr('¡Ya puedes abrirlo!') : tr('Se abre cuando termine la temporada');
    } else {
      title = tr('De {name}', {'name': g.sender?.displayName ?? tr('alguien especial')});
      subtitle = g.status == 'refunded' ? tr('Reembolsado a quien lo envió') : tr('Abierto · +{net}', {'net': g.net?.formatted ?? ''});
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Tx.surface3,
        borderRadius: BorderRadius.circular(Tx.radiusMd),
        child: InkWell(
          borderRadius: BorderRadius.circular(Tx.radiusMd),
          onTap: () {
            if (canOpen && g.treeId != null) {
              openXmasTree(context, treeId: g.treeId, openGiftId: g.id).then((_) => _refresh());
            } else if (sent || !g.isPending) {
              showXmasGiftDetail(context, g, s, recipientView: !sent);
            } else {
              toast(context, tr('Es un regalo secreto: lo podrás abrir cuando termine la temporada.'));
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              XmasGiftSwatch(color: g.color, hex: g.raw['hex'] is String ? g.raw['hex'] as String : null, size: 42, opened: g.isOpened),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(14.5, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.muted)),
                  if (g.createdAt != null) Text(timeAgo(g.createdAt), style: Tx.body(11.5, color: Tx.subtle)),
                ]),
              ),
              if (canOpen)
                XmasButton(label: tr('Abrir'), expand: false, height: 36, onPressed: () => openXmasTree(context, treeId: g.treeId, openGiftId: g.id).then((_) => _refresh()))
              else if (sent && g.treeId != null)
                IconButton(icon: Icon(CupertinoIcons.tree, color: Tx.muted), onPressed: () => openXmasTree(context, treeId: g.treeId)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _memoryTile(XmasMemory m) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Tx.surface3,
        borderRadius: BorderRadius.circular(Tx.radiusLg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openXmasTree(context, treeId: m.treeId),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 110,
              child: Stack(fit: StackFit.expand, children: [
                if ((m.coverUrl ?? '').isNotEmpty)
                  NetImage(m.coverUrl)
                else
                  const DecoratedBox(
                    decoration: BoxDecoration(gradient: xmasPineGradient),
                  ),
                Container(color: Colors.black.withAlpha(70)),
                Center(
                  child: Text(tr('Navidad {year}', {'year': m.year}), style: TxDark.display(20, weight: FontWeight.w800, color: xmasGold)),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (m.message.isNotEmpty) Text(m.message, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(13.5)),
                const SizedBox(height: 6),
                Text(
                  [
                    plural(m.gifts, 'regalo', 'regalos'),
                    plural(m.participants, 'persona', 'personas'),
                    if (m.raised != null) tr('{amount} recibidos', {'amount': m.raised!.formatted}),
                    if (m.pending > 0) tr('{n} sin abrir', {'n': m.pending}),
                  ].join(' · '),
                  style: Tx.body(12.5, color: Tx.muted),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
