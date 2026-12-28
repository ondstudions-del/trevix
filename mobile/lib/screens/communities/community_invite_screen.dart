import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/tx_motion.dart';

class _Candidate {
  _Candidate(this.user, this.mutual, this.invited);
  final User user;
  final bool mutual;
  final bool invited;
}

/// Elegir amigos para invitarlos a una comunidad.
class CommunityInviteScreen extends StatefulWidget {
  const CommunityInviteScreen({super.key, required this.community});

  final Community community;

  @override
  State<CommunityInviteScreen> createState() => _CommunityInviteScreenState();
}

class _CommunityInviteScreenState extends State<CommunityInviteScreen> {
  final _search = TextEditingController();
  final Set<int> _selected = {};
  List<_Candidate> _items = [];
  bool _loading = true;
  bool _sending = false;
  Object? _error;
  int _max = 20;
  int _request = 0;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = ++_request;
    try {
      final q = _search.text.trim();
      final res = await api.get('communities/${widget.community.id}/invites', q.isEmpty ? null : {'q': q});
      if (!mounted || id != _request) return;
      setState(() {
        _items = [for (final j in res.list) _Candidate(User.fromJson(j), asBool(j['mutual']), asBool(j['invited']))];
        _max = asInt(res.meta['max'], 20);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted && id == _request) {
        setState(() {
          _loading = false;
          _error = e;
        });
      }
    }
  }

  void _toggle(_Candidate c) {
    if (c.invited) return;
    setState(() {
      if (_selected.remove(c.user.id)) return;
      if (_selected.length >= _max) {
        toast(context, tr('Puedes invitar hasta {n} personas a la vez.', {'n': _max}));
        return;
      }
      _selected.add(c.user.id);
    });
  }

  Future<void> _send() async {
    if (_selected.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final res = await api.post('communities/${widget.community.id}/invites', {'user_ids': _selected.toList()});
      if (!mounted) return;
      toast(context, asStr(res.map['message'], tr('Invitación enviada.')));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        toastError(context, e);
        setState(() => _sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GlassBar(title: tr('Invitar amigos')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _search,
            style: Tx.body(15),
            decoration: fieldDecoration(tr('Buscar amigos'), prefix: Icon(CupertinoIcons.search, color: Tx.subtle, size: 19)),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 350), _load);
            },
          ),
        ),
        Expanded(child: TxSwitcher(state: _loading ? 'loading' : (_error != null ? 'error' : (_items.isEmpty ? 'empty' : 'list')), child: _list())),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: GradientButton(
              label: _selected.isEmpty ? tr('Enviar invitación') : tr('Enviar invitación ({n})', {'n': _selected.length}),
              icon: CupertinoIcons.paperplane_fill,
              loading: _sending,
              onPressed: _selected.isEmpty ? null : _send,
            ),
          ),
        ),
      ]),
    );
  }

  Widget _list() {
    if (_loading) return const Loading();
    if (_error != null) {
      return ErrorState(error: _error!, onRetry: () {
        setState(() => _loading = true);
        _load();
      });
    }
    if (_items.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          icon: CupertinoIcons.person_2,
          title: tr('No hay a quién invitar'),
          message: tr('Aquí aparecen tus amigos y seguidores que aún no están en la comunidad.'),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: _items.length,
      itemBuilder: (context, i) {
        final c = _items[i];
        final on = _selected.contains(c.user.id);
        final header = i == 0 || _items[i - 1].mutual != c.mutual;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (header)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
              child: Text(c.mutual ? tr('Amigos') : tr('Seguidores'), style: Tx.body(13, weight: FontWeight.w700, color: Tx.muted)),
            ),
          InkWell(
            onTap: c.invited ? null : () => _toggle(c),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Row(children: [
                Avatar(user: c.user, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    NameLine(user: c.user),
                    Text('@${c.user.username}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13, color: Tx.muted)),
                  ]),
                ),
                if (c.invited)
                  Text(tr('Invitado'), style: Tx.body(13, weight: FontWeight.w600, color: Tx.subtle))
                else
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: on ? Tx.brand : null,
                      border: on ? null : Border.all(color: Tx.borderStrong, width: 1.5),
                    ),
                    child: on ? const Icon(CupertinoIcons.checkmark_alt, size: 16, color: Colors.white) : null,
                  ),
              ]),
            ),
          ),
        ]);
      },
    );
  }
}
