import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/haptics.dart';
import '../core/i18n.dart';
import '../core/routes.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'common.dart';
import 'follow_button.dart';

/// Personas sugeridas entre publicaciones del feed, al estilo de las tarjetas de seguir.
class FeedFollowSuggestions extends StatefulWidget {
  const FeedFollowSuggestions({super.key, required this.slot});

  final int slot;

  /// Carga las sugerencias antes de que el usuario llegue a ellas.
  static Future<void> preload() => _FeedFollowSuggestionsState._fetch();

  @override
  State<FeedFollowSuggestions> createState() => _FeedFollowSuggestionsState();
}

class _FeedFollowSuggestionsState extends State<FeedFollowSuggestions> {
  static Future<void>? _loading;
  static List<User> _people = [];
  static final _hidden = <int>{};

  static Future<void> _fetch() => _loading ??= () async {
        try {
          final res = await api.get('suggestions/users', {'limit': '18'});
          _people = res.list.map(User.fromJson).toList();
        } catch (_) {}
      }();

  @override
  void initState() {
    super.initState();
    if (_people.isEmpty) {
      _fetch().then((_) {
        if (mounted && _people.isNotEmpty) setState(() {});
      });
    }
  }

  Future<void> _dismiss(User user) async {
    TxHaptic.tap();
    setState(() => _hidden.add(user.id));
    try {
      await api.post('suggestions/users/${user.id}/dismiss');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final visible = _people.where((u) => !_hidden.contains(u.id) && !(u.relation?.following ?? false)).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    final start = (widget.slot * 3) % visible.length;
    final cards = <User>[];
    for (var i = 0; i < visible.length && cards.length < 8; i++) {
      cards.add(visible[(start + i) % visible.length]);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Text(tr('Sugerencias para ti'), style: Tx.display(22, weight: FontWeight.w700)),
        ),
        SizedBox(
          height: 292,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: cards.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => _SuggestCard(user: cards[i], onDismiss: () => _dismiss(cards[i])),
          ),
        ),
      ]),
    );
  }
}

class _SuggestCard extends StatelessWidget {
  const _SuggestCard({required this.user, required this.onDismiss});

  final User user;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final followers = user.followersCount == 1 ? tr('1 seguidor') : tr('{n} seguidores', {'n': compact(user.followersCount)});
    return Container(
      width: 196,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Tx.surface1,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Tx.border),
      ),
      child: Column(children: [
        Align(
          alignment: Alignment.topRight,
          child: GestureDetector(
            onTap: onDismiss,
            child: Icon(CupertinoIcons.xmark, size: 16, color: Tx.subtle),
          ),
        ),
        GestureDetector(
          onTap: () => openProfile(context, user.username),
          child: Avatar(user: user, size: 92),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: () => openProfile(context, user.username),
          child: NameLine(user: user, size: 16, weight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(followers, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13, color: Tx.muted)),
        if (user.mutualsCount > 0) ...[
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < user.mutualAvatars.length && i < 2; i++)
              Align(
                widthFactor: i == 0 ? 1 : .62,
                child: Container(
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Tx.surface1, width: 1.5)),
                  child: ClipOval(
                    child: NetImage(user.mutualAvatars[i], width: 18, height: 18, fit: BoxFit.cover),
                  ),
                ),
              ),
            if (user.mutualAvatars.isNotEmpty) const SizedBox(width: 6),
            Flexible(
              child: Text(tr('en común'), maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.muted)),
            ),
          ]),
        ] else if ((user.reason ?? '').isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(user.reason!, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.subtle)),
        ],
        const Spacer(),
        FollowButton(user: user, height: 40, expand: true, darkPill: true, onChanged: () {}),
      ]),
    );
  }
}
