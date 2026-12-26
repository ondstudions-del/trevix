import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/chat_media.dart';
import '../../core/chat_sender.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/user_tile.dart';

/// Reenviar uno o varios mensajes (videos, fotos, audios, texto…) a personas y grupos. Devuelve true si se reenvió.
class ForwardScreen extends StatefulWidget {
  ForwardScreen({super.key, Message? message, List<Message>? messages, this.max = 5, this.onlyGroup})
      : messages = messages ?? [if (message != null) message],
        assert(message != null || (messages != null && messages.isNotEmpty));

  final List<Message> messages;
  final int max;

  /// Grupo privado del que no se puede sacar nada: solo se reenvía dentro de él.
  final Conversation? onlyGroup;

  @override
  State<ForwardScreen> createState() => _ForwardScreenState();
}

class _ForwardScreenState extends State<ForwardScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<Conversation> _allGroups = const [];
  List<Conversation> _groups = const [];
  List<User>? _users;
  Object? _error;
  int _request = 0;
  final Map<String, User> _selectedUsers = {};
  final Map<int, Conversation> _selectedGroups = {};
  bool _sending = false;

  int get _selectedCount => _selectedUsers.length + _selectedGroups.length;

  @override
  void initState() {
    super.initState();
    final only = widget.onlyGroup;
    if (only != null) {
      _allGroups = [only];
      _groups = [only];
      _users = const [];
      _selectedGroups[only.id] = only;
      return;
    }
    _load('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load(String q) async {
    final id = ++_request;
    try {
      final List<User> users;
      List<Conversation> groups = _allGroups;
      if (q.isEmpty) {
        final res = await api.get('conversations');
        final convs = res.list.map(Conversation.fromJson).toList();
        groups = convs.where((c) => c.isGroup && c.available).toList();
        _allGroups = groups;
        users = convs.where((c) => !c.isGroup && c.available && !c.blocked).map((c) => c.user).toList();
      } else {
        final lower = q.toLowerCase();
        groups = _allGroups.where((g) => g.title.toLowerCase().contains(lower)).toList();
        final res = await api.get('messages/recipients', {'q': q});
        users = res.list.map(User.fromJson).toList();
      }
      if (id == _request && mounted) {
        setState(() {
          _groups = groups;
          _users = users;
          _error = null;
        });
      }
    } catch (e) {
      if (id == _request && mounted) setState(() => _error = e);
    }
  }

  void _toggleUser(User u) {
    setState(() {
      if (_selectedUsers.containsKey(u.username)) {
        _selectedUsers.remove(u.username);
      } else if (_selectedCount >= widget.max) {
        toast(context, tr('Puedes reenviarlo a {max} chats como máximo.', {'max': widget.max}), error: true);
      } else {
        _selectedUsers[u.username] = u;
      }
    });
  }

  void _toggleGroup(Conversation g) {
    setState(() {
      if (_selectedGroups.containsKey(g.id)) {
        _selectedGroups.remove(g.id);
      } else if (_selectedCount >= widget.max) {
        toast(context, tr('Puedes reenviarlo a {max} chats como máximo.', {'max': widget.max}), error: true);
      } else {
        _selectedGroups[g.id] = g;
      }
    });
  }

  /// Los mensajes cifrados no los puede leer el servidor: se descifran aquí y se vuelven a enviar (cifrados para cada
  /// chat que lo permita).
  Future<Map<String, String>> _sendEncrypted(Message m) async {
    final p = m.payload!;
    final myId = context.read<AppState>().me?.user.id ?? 0;
    String? path;
    if (p.type == 'image' || p.type == 'voice' || p.type == 'video') path = (await ChatMedia.load(m)).path;
    final g = p.gif;
    final size = p.file;
    final out = Outgoing(
      text: p.body,
      imagePath: p.type == 'image' ? path : null,
      videoPath: p.type == 'video' ? path : null,
      videoSeconds: p.type == 'video' ? p.duration : 0,
      videoWidth: (size?['w'] as num?)?.toInt() ?? 0,
      videoHeight: (size?['h'] as num?)?.toInt() ?? 0,
      voicePath: p.type == 'voice' ? path : null,
      voiceSeconds: p.duration,
      gif: g != null && p.type == 'gif'
          ? Gif(id: asStr(g['id']), kind: asStr(g['kind'], 'gif'), url: asStr(g['url']), width: asInt(g['w']), height: asInt(g['h']), title: asStr(g['title']))
          : null,
      location: p.type == 'location' ? p.location : null,
      sharedPost: p.sharedPost,
      forwarded: true,
    );
    final failed = <String, String>{};
    for (final username in _selectedUsers.keys) {
      try {
        await ChatSender.send(to: username, myId: myId, out: out);
      } on ApiException catch (e) {
        failed['@$username'] = e.message;
      }
    }
    for (final entry in _selectedGroups.entries) {
      try {
        await ChatSender.send(conversationId: entry.key, myId: myId, out: out);
      } on ApiException catch (e) {
        failed[entry.value.title] = e.message;
      }
    }
    return failed;
  }

  /// Se envían en orden, uno detrás de otro, para que lleguen como se eligieron.
  Future<void> _send() async {
    if (_selectedCount == 0 || _sending) return;
    setState(() => _sending = true);
    final failed = <String, String>{};
    var sentMessages = 0;
    try {
      for (final m in widget.messages) {
        final Map<String, String> errors;
        if (m.encrypted) {
          errors = await _sendEncrypted(m);
        } else {
          final res = await api.post('messages/${m.id}/forward', {
            if (_selectedUsers.isNotEmpty) 'to': _selectedUsers.keys.toList(),
            if (_selectedGroups.isNotEmpty) 'groups': _selectedGroups.keys.toList(),
          });
          errors = asMap(res.map['failed']).map((k, v) => MapEntry(k, '$v'));
        }
        failed.addAll(errors);
        if (errors.length < _selectedCount) sentMessages++;
        if (!mounted) return;
      }
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (!mounted) return;
    if (sentMessages > 0) {
      toast(
        context,
        widget.messages.length == 1
            ? (_selectedCount == 1 ? tr('Mensaje reenviado.') : tr('Mensaje reenviado a {n} chats.', {'n': _selectedCount}))
            : tr('{n} mensajes reenviados.', {'n': sentMessages}),
      );
    }
    if (failed.isNotEmpty) {
      final first = failed.entries.first;
      toast(context, tr('No se envió a {dest}: {error}', {'dest': first.key, 'error': first.value}), error: true);
    }
    if (sentMessages > 0) {
      Navigator.pop(context, true);
      return;
    }
    setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final users = _users;
    final hasAny = _groups.isNotEmpty || (users != null && users.isNotEmpty);
    return Scaffold(
      appBar: GlassBar(
        title: tr('Reenviar a'),
        actions: [
          TextButton(
            onPressed: _selectedCount == 0 || _sending ? null : _send,
            child: _sending
                ? const CupertinoActivityIndicator()
                : Text(_selectedCount == 0 ? tr('Enviar') : tr('Enviar ({n})', {'n': _selectedCount}),
                    style: Tx.body(16, weight: FontWeight.w700, color: _selectedCount == 0 ? Tx.subtle : Tx.accent)),
          ),
        ],
      ),
      body: Column(children: [
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(14), border: Border.all(color: Tx.border)),
          child: Row(children: [
            Icon(CupertinoIcons.arrowshape_turn_up_right, size: 18, color: Tx.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.messages.length == 1 ? widget.messages.first.summary : tr('{n} mensajes', {'n': widget.messages.length}),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Tx.body(14, color: Tx.muted),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), () => _load(v.trim()));
            },
            style: Tx.body(15),
            decoration: fieldDecoration(tr('Buscar personas o grupos'), prefix: Icon(CupertinoIcons.search, color: Tx.subtle, size: 20)),
          ),
        ),
        if (_selectedCount > 0)
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final g in _selectedGroups.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InputChip(
                      avatar: Icon(CupertinoIcons.person_2_fill, size: 15, color: Tx.accent),
                      label: Text(g.title, style: Tx.body(13)),
                      onDeleted: () => _toggleGroup(g),
                      backgroundColor: Tx.surface3,
                      side: BorderSide(color: Tx.border),
                    ),
                  ),
                for (final u in _selectedUsers.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InputChip(
                      label: Text('@${u.username}', style: Tx.body(13)),
                      onDeleted: () => _toggleUser(u),
                      backgroundColor: Tx.surface3,
                      side: BorderSide(color: Tx.border),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: _error != null
              ? ErrorState(error: _error!, onRetry: () => _load(_search.text.trim()))
              : users == null
                  ? const Loading()
                  : !hasAny
                      ? EmptyState(icon: CupertinoIcons.person_crop_circle_badge_xmark, title: tr('Sin resultados'), message: tr('Busca por nombre, usuario o grupo.'))
                      : ListView(
                          children: [
                            if (_groups.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                                child: Text(tr('Grupos'), style: Tx.body(12.5, weight: FontWeight.w700, color: Tx.subtle)),
                              ),
                              for (final g in _groups)
                                ListTile(
                                  onTap: () => _toggleGroup(g),
                                  leading: Avatar(user: g.user, size: 42),
                                  title: Text(g.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(15, weight: FontWeight.w600)),
                                  subtitle: Text(
                                    (g.group?.membersCount ?? 0) > 0 ? tr('{n} miembros', {'n': g.group!.membersCount}) : tr('Grupo'),
                                    style: Tx.body(12.5, color: Tx.subtle),
                                  ),
                                  trailing: Icon(
                                    _selectedGroups.containsKey(g.id) ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                                    color: _selectedGroups.containsKey(g.id) ? Tx.accent : Tx.subtle,
                                    size: 24,
                                  ),
                                ),
                            ],
                            if (users.isNotEmpty) ...[
                              if (_groups.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                                  child: Text(tr('Personas'), style: Tx.body(12.5, weight: FontWeight.w700, color: Tx.subtle)),
                                ),
                              for (final u in users)
                                UserTile(
                                  user: u,
                                  onTap: () => _toggleUser(u),
                                  trailing: Icon(
                                    _selectedUsers.containsKey(u.username) ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                                    color: _selectedUsers.containsKey(u.username) ? Tx.accent : Tx.subtle,
                                    size: 24,
                                  ),
                                ),
                            ],
                          ],
                        ),
        ),
      ]),
    );
  }
}
