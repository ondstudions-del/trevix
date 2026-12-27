import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/xmas.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../wallet/wallet_screen.dart';
import 'xmas_preview.dart';
import 'xmas_widgets.dart';
import '../../widgets/emoji_text.dart';

/// Hoja «Dejar un regalo»: vista 3D en vivo, valor, papel, tamaño, textura, moño y nota; varios regalos y resumen antes de pagar.
/// Devuelve la respuesta del servidor (con los regalos creados) o null si no se envió.
Future<Json?> showXmasSendSheet(BuildContext context, XmasTreeView tree) => showModalBottomSheet<Json>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _XmasSendSheet(tree: tree),
    );

class _XmasSendSheet extends StatefulWidget {
  const _XmasSendSheet({required this.tree});

  final XmasTreeView tree;

  @override
  State<_XmasSendSheet> createState() => _XmasSendSheetState();
}

class _XmasSendSheetState extends State<_XmasSendSheet> {
  late final XmasSeason _s = widget.tree.season;
  final _note = EmojiEditingController();
  late int _price;
  late String _color;
  late String _size;
  late String _texture;
  late String _bow;
  int _qty = 1;
  final List<XmasDraft> _cart = [];
  String? _batchKey;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final prices = _s.prices.map((p) => p.cents).toList();
    _price = prices.contains(100) ? 100 : (prices.isNotEmpty ? prices.first : 100);
    String pick(List<XmasOption> l, String want) => l.any((o) => o.key == want) ? want : (l.isNotEmpty ? l.first.key : want);
    _color = pick(_s.colors, 'rojo');
    _size = pick(_s.sizes, 'mediano');
    _texture = pick(_s.textures, 'brillante');
    _bow = pick(_s.bows, 'clasico');
    _note.addListener(_changed);
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _changed() {
    _batchKey = null;
    if (mounted) setState(() {});
  }

  void _set(VoidCallback f) => setState(() {
        f();
        _batchKey = null;
      });

  String get _owner => widget.tree.owner?.displayName ?? '';

  XmasOption? _opt(List<XmasOption> l, String k) => l.where((o) => o.key == k).firstOrNull;

  XmasDraft _current() => XmasDraft(priceCents: _price, color: _color, size: _size, texture: _texture, bow: _bow, note: _note.text.trim());

  List<XmasDraft> get _items => _cart.isNotEmpty ? _cart : List.generate(_qty, (_) => _current());

  int get _room => _s.batchMax - _cart.length;

  Map<String, Object?> get _previewGift => {
        'color': _color,
        'hex': _opt(_s.colors, _color)?.hex,
        'scale': _opt(_s.sizes, _size)?.scale ?? 1,
        'texture': _texture,
        'bow': _bow,
        'to': _owner.isEmpty ? null : tr('Para {name}', {'name': _owner}),
      };

  void _addToCart() {
    final n = _qty.clamp(0, _room);
    if (n <= 0) {
      toast(context, tr('Puedes dejar hasta {n} regalos por envío.', {'n': _s.batchMax}), error: true);
      return;
    }
    _set(() {
      for (var i = 0; i < n; i++) {
        _cart.add(_current());
      }
      _qty = 1;
      _note.text = '';
    });
  }

  Future<void> _submit() async {
    final items = _items;
    if (items.isEmpty) return;
    final total = items.fold<int>(0, (s, d) => s + d.priceCents);
    final net = items.fold<int>(0, (s, d) => s + _s.net(d.priceCents));
    final ok = await confirm(
      context,
      items.length == 1 ? tr('Confirmar tu regalo') : tr('Confirmar {n} regalos', {'n': items.length}),
      tr('Total: {total}. {name} recibirá {net} al abrirlos (comisión de TREVIX {pct} %). Es secreto hasta el final de la temporada y se descuenta de tu monedero.', {
        'total': Money.local(total).formatted,
        'name': _owner,
        'net': Money.local(net).formatted,
        'pct': _s.commission,
      }),
      action: tr('Pagar {total}', {'total': Money.local(total).formatted}),
    );
    if (!ok || !mounted) return;
    setState(() => _sending = true);
    final key = _batchKey ??= XmasApi.newBatchKey();
    try {
      final res = await XmasApi.send(widget.tree.id, items, key);
      if (mounted) Navigator.pop(context, res);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      if (e.status != 0 && e.status < 500) _batchKey = null;
      if (e.status == 402) {
        if (await confirm(context, tr('Saldo insuficiente'), e.message, action: tr('Ir al monedero')) && mounted) {
          push(context, const WalletScreen());
        }
      } else {
        toastError(context, e);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      toastError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final total = items.fold<int>(0, (s, d) => s + d.priceCents);
    final net = items.fold<int>(0, (s, d) => s + _s.net(d.priceCents));
    final hex = _opt(_s.colors, _color)?.hex;
    final hasNote = _note.text.trim().isNotEmpty;
    return SheetFrame(
      padding: const EdgeInsets.only(bottom: 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .9),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
            child: Row(children: [
              const XmasBadge(size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Dejar un regalo'), style: Tx.display(19, weight: FontWeight.w800)),
                  Text(tr('Bajo el árbol de {name}', {'name': _owner}), maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.muted)),
                ]),
              ),
            ]),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              children: [
                _preview(hex, hasNote),
                _label(CupertinoIcons.money_dollar_circle, tr('Valor')),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final p in _s.prices) _XChip(label: p.formatted, selected: _price == p.cents, onTap: () => _set(() => _price = p.cents)),
                ]),
                _label(CupertinoIcons.paintbrush, tr('Papel')),
                SizedBox(
                  height: 66,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _s.colors.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) => _colorTile(_s.colors[i]),
                  ),
                ),
                _label(CupertinoIcons.cube, tr('Tamaño')),
                _chips(_s.sizes, _size, (k) => _size = k),
                _label(CupertinoIcons.sparkles, tr('Textura')),
                _chips(_s.textures, _texture, (k) => _texture = k),
                _label(CupertinoIcons.gift, tr('Moño')),
                _chips(_s.bows, _bow, (k) => _bow = k),
                _label(CupertinoIcons.envelope, tr('Nota (opcional)')),
                TextField(
                  controller: _note,
                  maxLength: _s.noteMax,
                  maxLines: 3,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: fieldDecoration(tr('Escribe algo bonito… solo lo leerá al abrirlo')),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                  decoration: BoxDecoration(color: Tx.surface3, borderRadius: BorderRadius.circular(Tx.radiusMd), border: Border.all(color: Tx.border)),
                  child: Row(children: [
                    Text(tr('Cantidad'), style: Tx.body(14, weight: FontWeight.w600)),
                    const Spacer(),
                    _stepper(),
                    const SizedBox(width: 10),
                    SoftButton(label: tr('Agregar'), icon: CupertinoIcons.plus, height: 36, onPressed: _room > 0 ? _addToCart : null),
                  ]),
                ),
                if (_cart.isNotEmpty) ...[
                  _label(CupertinoIcons.list_bullet, tr('Tus regalos ({n})', {'n': _cart.length})),
                  for (var i = 0; i < _cart.length; i++) _cartRow(i),
                ],
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Tx.surface3,
                    borderRadius: BorderRadius.circular(Tx.radiusLg),
                    border: Border.all(color: Tx.alpha(xmasGold, .35)),
                  ),
                  child: Column(children: [
                    _row(items.length == 1 ? tr('1 regalo') : tr('{n} regalos', {'n': items.length}), Money.local(total).formatted, strong: true),
                    _row(tr('Comisión de TREVIX ({pct} %)', {'pct': _s.commission}), '− ${Money.local(total - net).formatted}'),
                    _row(tr('{name} recibirá al abrirlos', {'name': _owner}), Money.local(net).formatted),
                    Divider(height: 18, color: Tx.border),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(CupertinoIcons.lock_fill, size: 14, color: Tx.muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr('Es secreto: verá que tiene regalos, pero no quién los dejó, el valor ni la nota hasta que termine la temporada. El dinero queda guardado y se acredita cuando abra cada regalo.'),
                          style: Tx.body(11.5, color: Tx.muted, height: 1.35),
                        ),
                      ),
                    ]),
                  ]),
                ),
                const SizedBox(height: 14),
                XmasButton(
                  label: tr('Revisar y pagar {total}', {'total': Money.local(total).formatted}),
                  icon: CupertinoIcons.gift_fill,
                  loading: _sending,
                  onPressed: _sending ? null : _submit,
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _preview(String? hex, bool hasNote) {
    final summary = [
      xmasOptionLabel(_s.sizes, _size),
      xmasOptionLabel(_s.textures, _texture),
      '${tr('moño')} ${xmasOptionLabel(_s.bows, _bow).toLowerCase()}',
    ].join(' · ');
    return Container(
      height: 240,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Tx.radiusLg + 2),
        border: Border.all(color: Tx.alpha(xmasGold, .45)),
        boxShadow: [BoxShadow(color: Tx.alpha(xmasRed, .22), blurRadius: 22, offset: const Offset(0, 8))],
      ),
      child: Stack(fit: StackFit.expand, children: [
        XmasGiftPreview(gift: _previewGift, fallbackColor: _color, fallbackHex: hex),
        Positioned(
          left: 10,
          right: 10,
          bottom: 10,
          child: IgnorePointer(
            child: Row(children: [
              Flexible(child: _overlayPill(Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: TxDark.body(11.5, weight: FontWeight.w600)))),
              if (hasNote) ...[
                const SizedBox(width: 6),
                _overlayPill(Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(CupertinoIcons.envelope_fill, size: 12, color: xmasGold),
                  const SizedBox(width: 4),
                  Text(tr('Con nota'), style: TxDark.body(11.5, weight: FontWeight.w600)),
                ])),
              ],
              const Spacer(),
              _overlayPill(Text(Money.local(_price).formatted, style: TxDark.display(13, weight: FontWeight.w800, color: xmasGold))),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _overlayPill(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(color: Tx.alpha(Colors.black, .45), borderRadius: BorderRadius.circular(99), border: Border.all(color: TxDark.borderStrong)),
        child: child,
      );

  Widget _colorTile(XmasOption c) {
    final sel = _color == c.key;
    return GestureDetector(
      onTap: () => _set(() => _color = c.key),
      child: SizedBox(
        width: 54,
        child: Column(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: sel ? xmasRedGradient : null,
              border: sel ? null : Border.all(color: Colors.transparent),
            ),
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(12)),
              child: XmasGiftSwatch(color: c.key, hex: c.hex, size: 36, ribbon: false),
            ),
          ),
          const SizedBox(height: 4),
          Text(c.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Tx.body(10.5, color: sel ? Tx.text : Tx.muted, weight: sel ? FontWeight.w700 : FontWeight.w500)),
        ]),
      ),
    );
  }

  Widget _label(IconData icon, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
        child: Row(children: [
          Icon(icon, size: 15, color: xmasRed),
          const SizedBox(width: 6),
          Text(t, style: Tx.body(13, weight: FontWeight.w700, color: Tx.muted)),
        ]),
      );

  Widget _chips(List<XmasOption> list, String selected, void Function(String) onPick) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final o in list) _XChip(label: o.label, selected: selected == o.key, onTap: () => _set(() => onPick(o.key))),
      ]);

  Widget _stepper() {
    final max = _cart.isEmpty ? _s.batchMax : _room.clamp(1, _s.batchMax);
    Widget btn(IconData i, VoidCallback? f) => GestureDetector(
          onTap: f,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: Tx.surface2, shape: BoxShape.circle, border: Border.all(color: Tx.border)),
            child: Icon(i, size: 15, color: f == null ? Tx.subtle : Tx.text),
          ),
        );
    return Row(children: [
      btn(CupertinoIcons.minus, _qty > 1 ? () => _set(() => _qty--) : null),
      SizedBox(width: 32, child: Text('$_qty', textAlign: TextAlign.center, style: Tx.display(16, weight: FontWeight.w800))),
      btn(CupertinoIcons.plus, _qty < max ? () => _set(() => _qty++) : null),
    ]);
  }

  Widget _cartRow(int i) {
    final d = _cart[i];
    final hex = _opt(_s.colors, d.color)?.hex;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
      decoration: BoxDecoration(color: Tx.surface3, borderRadius: BorderRadius.circular(Tx.radiusMd), border: Border.all(color: Tx.border)),
      child: Row(children: [
        XmasGiftSwatch(color: d.color, hex: hex, size: 30),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            [xmasOptionLabel(_s.sizes, d.size), xmasOptionLabel(_s.textures, d.texture), xmasOptionLabel(_s.bows, d.bow)].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Tx.body(12.5),
          ),
        ),
        if (d.note.isNotEmpty) ...[Icon(CupertinoIcons.envelope_fill, size: 13, color: Tx.muted), const SizedBox(width: 6)],
        Text(Money.local(d.priceCents).formatted, style: Tx.body(13, weight: FontWeight.w700)),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: Icon(CupertinoIcons.xmark_circle_fill, size: 18, color: Tx.subtle),
          onPressed: () => _set(() => _cart.removeAt(i)),
        ),
      ]),
    );
  }

  Widget _row(String l, String v, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(l, style: Tx.body(12.5, color: Tx.muted))),
          Text(v, style: Tx.body(strong ? 15 : 13, weight: strong ? FontWeight.w800 : FontWeight.w600, color: strong ? Tx.text : null)),
        ]),
      );
}

/// Chip de opción con selección roja navideña.
class _XChip extends StatelessWidget {
  const _XChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          gradient: selected ? xmasRedGradient : null,
          color: selected ? null : Tx.surface3,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? Tx.alpha(xmasGold, .6) : Tx.border),
        ),
        child: Text(label, style: Tx.body(13.5, weight: FontWeight.w600, color: selected ? Colors.white : Tx.muted)),
      ),
    );
  }
}
