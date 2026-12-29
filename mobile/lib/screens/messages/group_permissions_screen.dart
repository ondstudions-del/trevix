import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/settings_tiles.dart';

/// Lo que pueden hacer los miembros de un grupo.
class GroupPermissionsScreen extends StatefulWidget {
  const GroupPermissionsScreen({super.key, required this.conversation, this.expanded = false});

  final Conversation conversation;
  final bool expanded;

  @override
  State<GroupPermissionsScreen> createState() => _GroupPermissionsScreenState();
}

class _GroupPermissionsScreenState extends State<GroupPermissionsScreen> {
  static const _media = <(String, IconData, String)>[
    ('photos', CupertinoIcons.photo, 'Fotos'),
    ('videos', CupertinoIcons.videocam, 'Videos'),
    ('stickers', CupertinoIcons.smiley, 'Stickers y GIF'),
    ('voice', CupertinoIcons.mic, 'Mensajes de voz'),
    ('polls', CupertinoIcons.chart_bar_alt_fill, 'Encuestas'),
    ('link_previews', CupertinoIcons.link, 'Vista previa de enlaces'),
    ('reactions', CupertinoIcons.heart, 'Reacciones'),
  ];

  late Map<String, bool> _saved = {
    'messages': !(widget.conversation.group?.onlyAdminsCanSend ?? false),
    ...(widget.conversation.group?.permissions ?? GroupInfo.defaultPermissions),
  };
  late final Map<String, bool> _values = {..._saved};
  late bool _open = widget.expanded;
  bool _saving = false;

  bool _on(String key) => _values[key] ?? false;

  void _set(String key, bool value) => setState(() => _values[key] = value);

  int get _mediaCount => _media.where((m) => _on(m.$1)).length;

  bool get _dirty => !mapEquals(_saved, _values);

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final sent = {..._values};
    try {
      final res = await api.patch('groups/${widget.conversation.id}', {'permissions': sent});
      if (!mounted) return;
      _saved = sent;
      toast(context, asStr(res.map['message'], tr('Guardado.')));
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      toastError(context, e);
      setState(() => _saving = false);
    }
  }

  Widget _toggle(String key, IconData icon, Color color, String label, {String? subtitle}) => SettingsRow(
        icon: icon,
        color: color,
        label: label,
        subtitle: subtitle,
        onTap: _saving ? null : () => _set(key, !_on(key)),
        trailing: TxSwitch(value: _on(key), onChanged: _saving ? null : (v) => _set(key, v)),
      );

  Widget _mediaRow((String, IconData, String) item) {
    final (key, icon, label) = item;
    final on = _on(key);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: _saving ? null : () => _set(key, !on),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(58, 11, 16, 11),
          child: Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: on ? Tx.brand : null,
                border: Border.all(color: on ? Colors.transparent : Tx.borderStrong, width: 1.6),
              ),
              child: AnimatedScale(
                scale: on ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutBack,
                child: const Icon(CupertinoIcons.checkmark_alt, size: 15, color: Colors.white),
              ),
            ),
            const SizedBox(width: 12),
            Icon(icon, size: 17, color: Tx.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(tr(label), style: Tx.body(14.5))),
          ]),
        ),
      ),
    );
  }

  Widget _mediaBlock() {
    final count = _mediaCount;
    return Column(children: [
      SettingsRow(
        icon: CupertinoIcons.photo_fill_on_rectangle_fill,
        color: Tx.blue,
        label: tr('Enviar multimedia'),
        subtitle: tr('{n} de {total}', {'n': count, 'total': _media.length}),
        onTap: () => setState(() => _open = !_open),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: AnimatedRotation(
                turns: _open ? .5 : 0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: Icon(CupertinoIcons.chevron_down, size: 16, color: Tx.subtle),
              ),
            ),
          ),
          TxSwitch(
            value: count > 0,
            onChanged: _saving
                ? null
                : (v) => setState(() {
                      for (final m in _media) {
                        _values[m.$1] = v;
                      }
                    }),
          ),
        ]),
      ),
      ClipRect(
        child: AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(padding: const EdgeInsets.only(bottom: 6), child: Column(children: [for (final m in _media) _mediaRow(m)]))
              : const SizedBox(width: double.infinity),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GlassBar(title: tr('Permisos')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        SettingsGroup(
          title: tr('Qué pueden hacer los miembros de este grupo'),
          footer: tr('Los administradores y moderadores conservan sus permisos.'),
          children: [
            _toggle('messages', CupertinoIcons.chat_bubble_text_fill, Tx.purple500, tr('Enviar mensajes')),
            _mediaBlock(),
            _toggle('add_members', CupertinoIcons.person_add_solid, Tx.cyan, tr('Añadir usuarios')),
            _toggle('pin_messages', CupertinoIcons.pin_fill, Tx.warning, tr('Fijar mensajes')),
            _toggle('edit_info', CupertinoIcons.pencil, Tx.pink, tr('Editar info. del chat'),
                subtitle: tr('Nombre, descripción, foto y portada')),
          ],
        ),
        if (!_on('messages'))
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
            child: Text(tr('Solo los administradores y moderadores podrán enviar mensajes.'), style: Tx.body(13, color: Tx.warning)),
          ),
      ]),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: GradientButton(label: tr('Guardar cambios'), loading: _saving, onPressed: _dirty ? _save : null),
      ),
    );
  }
}
