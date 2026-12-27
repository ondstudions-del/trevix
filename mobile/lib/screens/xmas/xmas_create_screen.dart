import '../editor/media_editor_screen.dart';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/xmas.dart';
import '../../widgets/common.dart';
import 'xmas_tree_screen.dart';
import 'xmas_widgets.dart';
import '../../widgets/emoji_text.dart';

/// «Crear publicación de REGALOS DE NAVIDAD»: portada opcional, mensaje, a quién se muestra y vista previa.
/// Crea el árbol de la temporada y su publicación; al terminar abre el árbol 3D.
class XmasCreateScreen extends StatefulWidget {
  const XmasCreateScreen({super.key, this.initialMessage = ''});

  final String initialMessage;

  @override
  State<XmasCreateScreen> createState() => _XmasCreateScreenState();
}

class _XmasCreateScreenState extends State<XmasCreateScreen> {
  late final _message = EmojiEditingController(text: widget.initialMessage);
  XFile? _cover;
  String _visibility = 'public';
  bool _saving = false;
  XmasSeason? _season;
  String? _error;

  @override
  void initState() {
    super.initState();
    _season = XmasApi.cachedSeason;
    XmasApi.season().then((s) {
      if (mounted) setState(() => _season = s);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90, maxWidth: 2400);
      if (f == null || !mounted) return;
      final editedPath = await editImageBeforeUpload(context, f.path);
      if (editedPath == null || !mounted) return;
      final editedFile = editedPath == f.path ? f : XFile(editedPath);
      setState(() => _cover = editedFile);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _create() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final view = await XmasApi.createTree(message: _message.text.trim(), visibility: _visibility, coverPath: _cover?.path);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(CupertinoPageRoute<void>(fullscreenDialog: true, builder: (_) => XmasTreeScreen(treeId: view.id)));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.field('message') ?? e.message);
    } catch (e) {
      if (mounted) toastError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _season;
    final closed = s != null && !s.isActive;
    final me = context.watch<AppState>().me?.user;
    return Scaffold(
      appBar: GlassBar(title: tr('Regalos de Navidad')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 40), children: [
        _hero(s),
        const SizedBox(height: 14),
        _card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (me != null)
              Row(children: [
                Avatar(user: me, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    NameLine(user: me, size: 14.5),
                    const SizedBox(height: 2),
                    Row(children: [
                      Icon(_visibility == 'public' ? CupertinoIcons.globe : CupertinoIcons.person_2_fill, size: 12, color: Tx.muted),
                      const SizedBox(width: 4),
                      Text(_visibility == 'public' ? tr('Público') : tr('Seguidores'), style: Tx.body(12, color: Tx.muted)),
                    ]),
                  ]),
                ),
              ]),
            const SizedBox(height: 12),
            TextField(
              controller: _message,
              maxLength: 500,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: fieldDecoration(tr('¡Déjame un regalo bajo mi árbol de Navidad!'), error: _error),
            ),
            Text(tr('Así se verá en el feed'), style: Tx.body(12, weight: FontWeight.w600, color: Tx.subtle)),
            const SizedBox(height: 8),
            IgnorePointer(child: XmasPostBanner(giftsCount: 0, cta: tr('Dejar un regalo'), ctaIcon: CupertinoIcons.gift_fill)),
          ]),
        ),
        _section(tr('¿Quién puede verla?')),
        Row(children: [
          Expanded(child: _visibilityCard('public', CupertinoIcons.globe, tr('Público'), tr('Cualquiera puede dejarte un regalo'))),
          const SizedBox(width: 10),
          Expanded(child: _visibilityCard('followers', CupertinoIcons.person_2_fill, tr('Seguidores'), tr('Solo quienes te siguen'))),
        ]),
        _section(tr('Cómo funciona')),
        _card(
          child: Column(children: [
            _how(CupertinoIcons.gift_fill, xmasRed, tr('Tus amigos dejan regalos'), tr('Bajo tu árbol 3D, hasta el 1 de enero.')),
            _how(CupertinoIcons.lock_fill, xmasGold, tr('Todo es secreto'), tr('Ves cuántos llegan, pero no quién, el valor ni la nota.')),
            _how(CupertinoIcons.calendar, const Color(0xFF60A5FA), tr('Se abren al final'), tr('Cuando termina la temporada abres cada regalo.')),
            _how(
              CupertinoIcons.creditcard_fill,
              xmasGreen,
              tr('Directo a tu monedero'),
              s == null
                  ? tr('El valor, menos la comisión de TREVIX, se acredita al abrirlo.')
                  : tr('El valor, menos la comisión de TREVIX ({pct} %), se acredita al abrirlo.', {'pct': s.commission}),
              last: true,
            ),
          ]),
        ),
        const SizedBox(height: 20),
        XmasButton(
          label: closed ? s.statusLabel : tr('Crear mi árbol de Navidad'),
          icon: closed ? null : CupertinoIcons.sparkles,
          loading: _saving,
          onPressed: _saving || closed ? null : _create,
        ),
        if (s != null && s.isActive) ...[
          const SizedBox(height: 10),
          Text(
            s.daysRemaining == 1 ? tr('Queda 1 día de temporada.') : tr('Quedan {n} días de temporada.', {'n': s.daysRemaining}),
            textAlign: TextAlign.center,
            style: Tx.body(12.5, color: Tx.muted),
          ),
        ],
      ]),
    );
  }

  Widget _hero(XmasSeason? s) {
    return GestureDetector(
      onTap: _pickCover,
      child: Container(
        height: 200,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Tx.radiusLg + 2),
          border: Border.all(color: Tx.alpha(xmasGold, .55)),
          boxShadow: [BoxShadow(color: Tx.alpha(xmasPine, .35), blurRadius: 22, offset: const Offset(0, 8))],
        ),
        child: Stack(fit: StackFit.expand, children: [
          if (_cover != null) ...[
            Image.file(File(_cover!.path), fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x22000000), Color(0xCC000000)]),
              ),
            ),
          ] else ...[
            const DecoratedBox(decoration: BoxDecoration(gradient: xmasPineGradient)),
            const XmasSnow(),
            Positioned(
              right: -30,
              top: -30,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Tx.alpha(xmasGold, .3), Tx.alpha(xmasGold, 0)])),
              ),
            ),
            const Positioned(right: 22, bottom: 18, child: XmasTreeMark(size: 120)),
          ],
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: Tx.alpha(Colors.black, .3), borderRadius: BorderRadius.circular(99), border: Border.all(color: Tx.alpha(xmasGold, .45))),
                child: Text(s == null ? tr('Temporada navideña') : tr('Temporada {y}', {'y': s.year}),
                    style: Tx.body(11, weight: FontWeight.w700, color: xmasGold)),
              ),
              const Spacer(),
              Text('REGALOS\nDE NAVIDAD', style: Tx.display(26, weight: FontWeight.w800, color: Colors.white).copyWith(height: 1.0, letterSpacing: .4)),
              const SizedBox(height: 6),
              Text(tr('Tu árbol 3D para recibir regalos sorpresa'), style: Tx.body(12.5, color: Colors.white.withValues(alpha: .8))),
              const SizedBox(height: 12),
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(color: Tx.alpha(Colors.white, .16), borderRadius: BorderRadius.circular(12), border: Border.all(color: Tx.alpha(Colors.white, .25))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(CupertinoIcons.photo, color: Colors.white, size: 15),
                    const SizedBox(width: 6),
                    Text(_cover == null ? tr('Agregar portada (opcional)') : tr('Cambiar portada'),
                        style: Tx.body(12.5, weight: FontWeight.w600, color: Colors.white)),
                  ]),
                ),
                if (_cover != null) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => setState(() => _cover = null),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(color: Tx.alpha(Colors.white, .16), shape: BoxShape.circle, border: Border.all(color: Tx.alpha(Colors.white, .25))),
                      child: const Icon(CupertinoIcons.trash, size: 15, color: Colors.white),
                    ),
                  ),
                ],
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(Tx.radiusLg), border: Border.all(color: Tx.border)),
        child: child,
      );

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Text(t, style: Tx.display(16, weight: FontWeight.w700)),
      );

  Widget _visibilityCard(String key, IconData icon, String title, String sub) {
    final sel = _visibility == key;
    return GestureDetector(
      onTap: () => setState(() => _visibility = key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: sel ? Tx.alpha(xmasRed, .1) : Tx.surface2,
          borderRadius: BorderRadius.circular(Tx.radiusMd + 2),
          border: Border.all(color: sel ? xmasRed : Tx.border, width: sel ? 1.5 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(gradient: sel ? xmasRedGradient : null, color: sel ? null : Tx.surface3, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 16, color: sel ? Colors.white : Tx.muted),
            ),
            const Spacer(),
            Icon(sel ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle, size: 20, color: sel ? xmasRed : Tx.subtle),
          ]),
          const SizedBox(height: 10),
          Text(title, style: Tx.body(14, weight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(sub, maxLines: 2, style: Tx.body(11.5, color: Tx.muted, height: 1.3)),
        ]),
      ),
    );
  }

  Widget _how(IconData icon, Color color, String title, String sub, {bool last = false}) => Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: Tx.alpha(color, .14), borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Tx.body(14, weight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(sub, style: Tx.body(12.5, color: Tx.muted, height: 1.35)),
            ]),
          ),
        ]),
      );
}
