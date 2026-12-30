import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/location_share.dart';
import '../../core/session.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_text.dart';
import '../../widgets/settings_tiles.dart';
import '../../widgets/tx_motion.dart';

/// Filtro de spam y mensajes automáticos de bienvenida y ausencia (Ajustes › Chats y comunicación).
class ChatSettingsSection extends StatefulWidget {
  const ChatSettingsSection({super.key});

  @override
  State<ChatSettingsSection> createState() => _ChatSettingsSectionState();
}

class _ChatSettingsSectionState extends State<ChatSettingsSection> {
  static const _max = 300;

  Map<String, dynamic>? _settings;
  Object? _error;
  bool _saving = false;
  final _text = {'welcome': EmojiEditingController(), 'away': EmojiEditingController()};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final res = await api.get('me/chat-settings');
      if (!mounted) return;
      setState(() {
        _settings = Map<String, dynamic>.from(res.map);
        for (final e in _text.entries) {
          e.value.text = asStr(res.map['${e.key}_text']);
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  bool _on(String key) => asBool(_settings?[key]);

  Future<void> _save(Map<String, dynamic> changes, {bool notify = false}) async {
    final before = _settings;
    if (before == null || _saving) return;
    setState(() {
      _saving = true;
      _settings = {...before, ...changes};
    });
    try {
      final res = await api.patch('me/chat-settings', changes);
      if (!mounted) return;
      setState(() => _settings = Map<String, dynamic>.from(res.map));
      if (notify) toast(context, asStr(res.map['message'], tr('Guardado.')));
    } catch (e) {
      if (mounted) {
        setState(() => _settings = before);
        toastError(context, e);
      }
    }
    if (mounted) setState(() => _saving = false);
  }

  String _fallback(String kind) => kind == 'welcome'
      ? tr('¡Hola! Gracias por escribirme. Te respondo en cuanto pueda.')
      : tr('Ahora no estoy disponible. Te responderé más tarde.');

  void _toggle(String kind, bool value) {
    final controller = _text[kind]!;
    if (!value) {
      _save({'${kind}_enabled': false});
      return;
    }
    if (controller.text.trim().isEmpty) controller.text = _fallback(kind);
    _save({'${kind}_enabled': true, '${kind}_text': controller.text.trim()});
  }

  void _saveText(String kind) {
    final text = _text[kind]!.text.trim();
    if (text.isEmpty && _on('${kind}_enabled')) {
      toast(context, tr('Escribe el texto del mensaje automático.'), error: true);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _save({'${kind}_text': text}, notify: true);
  }

  Widget _autoReply(String kind, IconData icon, Color color, String label, String subtitle) {
    final controller = _text[kind]!;
    final enabled = _on('${kind}_enabled');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SettingsRow(
        icon: icon,
        color: color,
        label: label,
        subtitle: subtitle,
        trailing: TxSwitch(value: enabled, onChanged: _saving ? null : (v) => _toggle(kind, v)),
      ),
      AnimatedSize(
        duration: TxMotion.of(context),
        curve: TxMotion.curve,
        alignment: Alignment.topCenter,
        child: !enabled
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, _) {
                    final dirty = value.text.trim() != asStr(_settings?['${kind}_text']);
                    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      TextField(
                        controller: controller,
                        minLines: 2,
                        maxLines: 5,
                        maxLength: _max,
                        textCapitalization: TextCapitalization.sentences,
                        style: Tx.body(15),
                        decoration: fieldDecoration(_fallback(kind)),
                      ),
                      if (dirty) ...[
                        const SizedBox(height: 8),
                        GradientButton(label: tr('Guardar'), height: 40, expand: false, loading: _saving, onPressed: () => _saveText(kind)),
                      ],
                    ]);
                  },
                ),
              ),
      ),
    ]);
  }

  Future<void> _chooseMap(String audience) async {
    if (_saving) return;
    final uid = context.read<AppState>().me?.id;
    if (uid == null) return;
    if (audience == 'nobody') {
      await _save({'map_audience': 'nobody'});
      if (asStr(_settings?['map_audience']) == 'nobody') await LocationShare.forget(uid);
      return;
    }
    if (!_on('map_consent')) {
      if (!await LocationShare.askConsent(context, audience) || !mounted) return;
      await _save({'map_audience': audience, 'map_consent': true});
      if (!_on('map_consent')) return;
      final granted = await LocationShare.enable(uid);
      if (!granted && mounted) {
        toast(context, tr('TREVIX no tiene permiso de ubicación. Puedes activarlo en Ajustes.'), error: true);
      }
      return;
    }
    if (audience != asStr(_settings?['map_audience'])) await _save({'map_audience': audience});
  }

  Widget _mapSettings() {
    final available = _on('map_available');
    final audience = asStr(_settings?['map_audience'], 'friends');
    final sharing = _on('map_consent') && audience != 'nobody';
    final options = [
      ('friends', tr('Amigos'), CupertinoIcons.person_2_fill),
      ('followers', tr('Seguidores'), CupertinoIcons.person_3_fill),
      ('nobody', tr('No mostrar'), CupertinoIcons.eye_slash_fill),
    ];
    return SettingsGroup(
      title: tr('Mapa de ubicación'),
      footer: available
          ? tr('Muestra tu ubicación precisa de la última vez que entraste a TREVIX. Tus amigos son las personas que se siguen contigo mutuamente.')
          : tr('El mapa de ubicación solo está disponible para cuentas de mayores de edad.'),
      children: [
        SettingsRow(
          icon: CupertinoIcons.map_fill,
          color: Tx.success,
          label: tr('Mapa de ubicación'),
          subtitle: !available
              ? tr('No disponible')
              : sharing
                  ? (audience == 'followers' ? tr('Lo ven tus seguidores') : tr('Lo ven tus amigos'))
                  : tr('No estás compartiendo tu ubicación'),
        ),
        if (available)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (key, label, icon) in options)
                  PillChip(label: label, icon: icon, selected: audience == key, onTap: () => _chooseMap(key)),
              ]),
              if (!sharing && audience != 'nobody') ...[
                const SizedBox(height: 12),
                GradientButton(label: tr('Activar mapa'), height: 40, expand: false, loading: _saving, onPressed: () => _chooseMap(audience)),
              ],
            ]),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_settings == null) {
      return SettingsGroup(children: [
        SettingsRow(
          icon: CupertinoIcons.chat_bubble_2_fill,
          color: Tx.accent,
          label: tr('Bloquear mensajes SPAM'),
          subtitle: _error != null ? tr('No se pudieron cargar tus ajustes de chat. Toca para reintentar.') : null,
          trailing: _error == null ? const CupertinoActivityIndicator() : null,
          onTap: _error != null ? _load : null,
        ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SettingsGroup(children: [
        SettingsRow(
          icon: CupertinoIcons.exclamationmark_shield_fill,
          color: Tx.danger,
          label: tr('Bloquear mensajes SPAM'),
          subtitle: tr('Los chats nuevos sospechosos de personas que no sigues irán a la carpeta Spam, sin avisos.'),
          trailing: TxSwitch(value: _on('block_spam'), onChanged: _saving ? null : (v) => _save({'block_spam': v})),
        ),
      ]),
      if (_settings!.containsKey('map_audience')) _mapSettings(),
      SettingsGroup(
        title: tr('Respuestas automáticas'),
        footer: tr('TREVIX las envía por ti y se identifican como respuesta automática. Se guardan sin cifrar, también en los chats cifrados.'),
        children: [
          _autoReply('welcome', CupertinoIcons.hand_raised_fill, Tx.success, tr('Mensaje de bienvenida'),
              tr('Se envía una vez cuando alguien te escribe por primera vez.')),
          _autoReply('away', CupertinoIcons.moon_fill, Tx.purple, tr('Mensaje de ausencia'),
              tr('Mientras esté activo, responde como máximo una vez cada 12 horas en cada chat.')),
        ],
      ),
    ]);
  }
}
