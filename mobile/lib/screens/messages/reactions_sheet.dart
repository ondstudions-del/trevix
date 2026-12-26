import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/twemoji_emoji.dart';

class _Reactor {
  _Reactor(this.user, this.emoji, this.mine);

  final User user;
  final String emoji;
  final bool mine;
}

/// Quién reaccionó a un mensaje (como WhatsApp): pestaña «Todas» y una por emoji. Tocar la propia la quita.
Future<void> showReactionsSheet(BuildContext context, Message message, {VoidCallback? onRemoveMine}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _ReactionsSheet(message: message, onRemoveMine: onRemoveMine),
  );
}

class _ReactionsSheet extends StatefulWidget {
  const _ReactionsSheet({required this.message, this.onRemoveMine});

  final Message message;
  final VoidCallback? onRemoveMine;

  @override
  State<_ReactionsSheet> createState() => _ReactionsSheetState();
}

class _ReactionsSheetState extends State<_ReactionsSheet> {
  List<_Reactor>? _list;
  Object? _error;
  String? _tab;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('messages/${widget.message.id}/reactions');
      if (!mounted) return;
      setState(() {
        _list = [
          for (final e in res.list)
            _Reactor(User.fromJson(asMap(e['user'])), asStr(e['emoji']), asBool(e['is_mine'])),
        ];
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Widget _emoji(String e, double size) => TwemojiEmoji(e, size: size);

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final counts = <String, int>{};
    for (final r in list ?? const <_Reactor>[]) {
      counts[r.emoji] = (counts[r.emoji] ?? 0) + 1;
    }
    final tabs = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final shown = list == null ? const <_Reactor>[] : (_tab == null ? list : list.where((r) => r.emoji == _tab).toList());
    final height = MediaQuery.sizeOf(context).height * .62;

    Widget tab(String? emoji, int count) {
      final active = _tab == emoji;
      return GestureDetector(
        onTap: () => setState(() => _tab = emoji),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            gradient: active ? Tx.brandSoft : null,
            color: active ? null : Tx.surface3,
            borderRadius: BorderRadius.circular(Tx.radiusLg),
            border: Border.all(color: active ? Tx.alpha(Tx.purple500, .55) : Tx.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (emoji == null)
              Text(tr('Todas'), style: Tx.body(13.5, weight: FontWeight.w600))
            else
              _emoji(emoji, 18),
            const SizedBox(width: 6),
            Text('$count', style: Tx.body(13, weight: FontWeight.w600, color: active ? Tx.text : Tx.muted)),
          ]),
        ),
      );
    }

    return SheetFrame(
      child: SizedBox(
        height: height,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Text(tr('Reacciones'), style: Tx.display(18)),
          ),
          if (list != null && list.isNotEmpty)
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  tab(null, list.length),
                  for (final t in tabs) tab(t.key, t.value),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Divider(height: 1, color: Tx.border),
          Expanded(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(errorText(_error!), style: Tx.body(14, color: Tx.muted), textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        SoftButton(label: tr('Reintentar'), onPressed: () {
                          setState(() => _error = null);
                          _load();
                        }),
                      ]),
                    ),
                  )
                : list == null
                    ? const Center(child: CupertinoActivityIndicator())
                    : shown.isEmpty
                        ? Center(child: Text(tr('Nadie ha reaccionado todavía.'), style: Tx.body(14, color: Tx.muted)))
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            itemCount: shown.length,
                            itemBuilder: (context, i) {
                              final r = shown[i];
                              final canRemove = r.mine && widget.onRemoveMine != null;
                              return InkWell(
                                onTap: () {
                                  if (canRemove) {
                                    Navigator.of(context).pop();
                                    widget.onRemoveMine!();
                                  } else if (!r.mine) {
                                    Navigator.of(context).pop();
                                    openProfile(context, r.user.username);
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                                  child: Row(children: [
                                    Avatar(user: r.user, size: 42),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        r.mine
                                            ? Text(tr('Tú'), style: Tx.body(15, weight: FontWeight.w600))
                                            : NameLine(user: r.user),
                                        if (canRemove)
                                          Text(tr('Toca para quitarla'), style: Tx.body(12.5, color: Tx.muted))
                                        else if (!r.mine)
                                          Text('@${r.user.username}', style: Tx.body(12.5, color: Tx.muted)),
                                      ]),
                                    ),
                                    _emoji(r.emoji, 24),
                                  ]),
                                ),
                              );
                            },
                          ),
          ),
        ]),
      ),
    );
  }
}
