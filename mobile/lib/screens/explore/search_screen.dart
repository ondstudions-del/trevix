import 'dart:async';

import 'package:flutter/cupertino.dart';
import '../../widgets/tx_refresh.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/livekit_api.dart';
import '../../core/nav.dart';
import '../../core/paged.dart';
import '../../core/recent_searches.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/follow_button.dart';
import '../../widgets/media.dart';
import '../../widgets/paged_view.dart';
import '../../widgets/user_tile.dart';
import '../communities/communities_screen.dart';
import '../communities/community_widgets.dart';
import '../messages/group_screens.dart';
import 'explore_lives_viewer.dart';
import 'suggestions_screen.dart';

import '../../widgets/emoji_text.dart';
/// Buscar personas, grupos públicos o comunidades (botón de búsqueda del inicio).
/// Sin texto: hub de descubrimiento (sugerencias, lives, grupos y comunidades).
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  String _query = '';
  String _type = 'people';
  final Map<String, Paged<dynamic>> _results = {};

  List<User> _people = const [];
  List<Community> _communities = const [];
  List<Json> _groups = const [];
  List<LiveKitSession> _lives = const [];
  bool _hubLoading = true;
  Object? _hubError;

  static Map<String, String> get _types => {
        'people': tr('Personas'),
        'groups': tr('Grupos'),
        'communities': tr('Comunidades'),
      };

  @override
  void initState() {
    super.initState();
    recentSearches.load();
    _loadHub();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _focus.dispose();
    for (final p in _results.values) {
      p.dispose();
    }
    super.dispose();
  }

  Future<void> _loadHub() async {
    setState(() {
      _hubLoading = true;
      _hubError = null;
    });
    try {
      final res = await api.get('explore');
      var lives = <LiveKitSession>[];
      final lk = LiveKitConfig.of(context);
      if (lk != null && lk.live) {
        try {
          lives = await liveKitListLives();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _people = asList(res.map['people'], User.fromJson);
        _communities = asList(res.map['communities'], Community.fromJson);
        _groups = asList(res.map['groups'], (j) => Map<String, dynamic>.from(j));
        _lives = lives;
        _hubLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _hubError = e;
          _hubLoading = false;
        });
      }
    }
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final q = value.trim();
      if (q == _query || !mounted) return;
      for (final p in _results.values) {
        p.dispose();
      }
      _results.clear();
      setState(() => _query = q);
    });
  }

  Paged<dynamic> _paged(String type) => _results.putIfAbsent(type, () {
        dynamic parse(Json j) => switch (type) {
              'people' => User.fromJson(j),
              'groups' => j,
              _ => Community.fromJson(j),
            };
        return Paged<dynamic>('search', parse, query: {'q': _query, 'type': type});
      });

  void _openUser(User user) {
    recentSearches.add(user);
    openProfile(context, user.username);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Tx.bg,
      appBar: GlassBar(
        titleWidget: SizedBox(
          height: 40,
          child: TextField(
            controller: _search,
            focusNode: _focus,
            autofocus: true,
            onChanged: (v) {
              setState(() {});
              _onChanged(v);
            },
            textInputAction: TextInputAction.search,
            style: Tx.body(15),
            decoration: fieldDecoration(
              tr('Buscar personas, grupos o comunidades'),
              prefix: Icon(CupertinoIcons.search, color: Tx.subtle, size: 19),
              suffix: _search.text.isEmpty
                  ? null
                  : GestureDetector(
                      onTap: () {
                        _search.clear();
                        _onChanged('');
                        setState(() {});
                      },
                      child: Icon(CupertinoIcons.xmark_circle_fill, color: Tx.subtle, size: 18),
                    ),
            ).copyWith(contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12)),
          ),
        ),
      ),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            children: [
              for (final e in _types.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: PillChip(label: e.value, selected: _type == e.key, onTap: () => setState(() => _type = e.key)),
                ),
            ],
          ),
        ),
        Expanded(child: _query.isEmpty ? _hub() : _resultsView()),
      ]),
    );
  }

  Widget _hub() {
    if (_hubLoading && _people.isEmpty && _communities.isEmpty && _groups.isEmpty && _lives.isEmpty) {
      return const Loading();
    }
    if (_hubError != null && _people.isEmpty) {
      return ErrorState(
        error: _hubError!,
        onRetry: _loadHub,
      );
    }

    return TxRefresh(
      color: Tx.purple500,
      onRefresh: _loadHub,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        slivers: [
          SliverToBoxAdapter(child: _hero()),
          SliverToBoxAdapter(child: _recents()),
          if (_lives.isNotEmpty) ...[
            SliverToBoxAdapter(child: SectionTitle(tr('En vivo ahora'))),
            SliverToBoxAdapter(child: _livesStrip()),
          ],
          if (_people.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: SectionTitle(
                tr('Personas que quizá conozcas'),
                trailing: GestureDetector(
                  onTap: () => push(context, const SuggestionsScreen()),
                  child: Text(tr('Ver todas'), style: Tx.body(14, weight: FontWeight.w600, color: Tx.accent)),
                ),
              ),
            ),
            SliverToBoxAdapter(child: _peopleStrip()),
          ],
          if (_groups.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: SectionTitle(
                tr('Grupos para ti'),
                trailing: GestureDetector(
                  onTap: () => push(context, const PublicGroupsScreen()),
                  child: Text(tr('Ver todos'), style: Tx.body(14, weight: FontWeight.w600, color: Tx.accent)),
                ),
              ),
            ),
            ..._groups.take(5).map((g) => SliverToBoxAdapter(child: PublicGroupTile(group: g))),
          ],
          if (_communities.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: SectionTitle(
                tr('Comunidades'),
                trailing: GestureDetector(
                  onTap: () => push(context, const CommunitiesScreen()),
                  child: Text(tr('Ver todas'), style: Tx.body(14, weight: FontWeight.w600, color: Tx.accent)),
                ),
              ),
            ),
            SliverToBoxAdapter(child: _communitiesStrip()),
          ],
          if (_lives.isEmpty && _people.isEmpty && _groups.isEmpty && _communities.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: CupertinoIcons.search,
                title: tr('Encuentra personas'),
                message: tr('Busca por nombre, usuario, ciudad o intereses.'),
              ),
            ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 48)),
        ],
      ),
    );
  }

  Widget _hero() {
    final hint = switch (_type) {
      'groups' => tr('Descubre grupos públicos o escribe un nombre para buscar.'),
      'communities' => tr('Comunidades según tus intereses, o busca por nombre o tema.'),
      _ => tr('Sugerencias según tu red, ciudad e intereses. También puedes buscar por nombre o @usuario.'),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: Tx.brandSoft,
          border: Border.all(color: Tx.alpha(Tx.purple500, .28)),
        ),
        child: Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: Tx.brand,
              boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .35), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: Icon(
              _type == 'groups'
                  ? CupertinoIcons.person_3_fill
                  : _type == 'communities'
                      ? CupertinoIcons.person_2_square_stack_fill
                      : CupertinoIcons.search,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                switch (_type) {
                  'groups' => tr('Encuentra grupos'),
                  'communities' => tr('Encuentra comunidades'),
                  _ => tr('Encuentra personas'),
                },
                style: Tx.display(17, weight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(hint, style: Tx.body(13, color: Tx.muted, height: 1.35)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _recents() {
    return ValueListenableBuilder<List<User>>(
      valueListenable: recentSearches,
      builder: (context, users, _) {
        if (users.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(
              tr('Recientes'),
              trailing: GestureDetector(
                onTap: recentSearches.clear,
                child: Text(tr('Borrar todo'), style: Tx.body(14, weight: FontWeight.w600, color: Tx.accent)),
              ),
            ),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: users.length.clamp(0, 12),
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final u = users[i];
                  return GestureDetector(
                    onTap: () => _openUser(u),
                    onLongPress: () => recentSearches.remove(u.id),
                    child: SizedBox(
                      width: 72,
                      child: Column(children: [
                        Avatar(user: u, size: 56),
                        const SizedBox(height: 6),
                        TxEmojiText(
                          u.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Tx.body(12, weight: FontWeight.w600),
                        ),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _livesStrip() {
    return SizedBox(
      height: 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _lives.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final s = _lives[i];
          final host = s.hostUser ??
              User(
                id: s.hostId ?? 0,
                username: s.hostUsername ?? '',
                displayName: s.hostName ?? tr('En vivo'),
                avatarUrl: s.hostAvatar,
              );
          final cover = s.coverUrl ?? host.avatarUrl;
          return GestureDetector(
            onTap: () => openExploreLives(context, sessions: _lives, initialIndex: i),
            child: SizedBox(
              width: 108,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(fit: StackFit.expand, children: [
                        if (cover != null)
                          NetImage(cover, fit: BoxFit.cover)
                        else
                          ColoredBox(
                            color: Tx.surface3,
                            child: Center(child: Avatar(user: host, size: 48)),
                          ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [Colors.black.withAlpha(160), Colors.transparent],
                            ),
                          ),
                        ),
                        const Positioned(top: 8, left: 8, child: _LiveBadge()),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TxEmojiText(
                    host.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tx.body(12, weight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _peopleStrip() {
    return SizedBox(
      height: 232,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _people.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final user = _people[i];
          return _SuggestPersonCard(
            key: ValueKey('search-suggest-${user.id}'),
            user: user,
            onOpen: () => _openUser(user),
            onDismissed: () => setState(() => _people = _people.where((u) => u.id != user.id).toList()),
          );
        },
      ),
    );
  }

  Widget _communitiesStrip() {
    return SizedBox(
      height: 190,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _communities.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => CommunityCard(community: _communities[i]),
      ),
    );
  }

  Widget _resultsView() {
    return PagedView<dynamic>(
      key: ValueKey('search-$_type-$_query'),
      paged: _paged(_type),
      empty: EmptyState(
        icon: CupertinoIcons.search,
        title: tr('Sin resultados'),
        message: tr('No encontramos nada para «{query}».', {'query': _query}),
      ),
      itemBuilder: (context, item, i) {
        if (item is User) return UserTile(user: item, onTap: () => _openUser(item));
        if (item is Community) return CommunityTile(community: item);
        if (item is Map<String, dynamic>) return PublicGroupTile(group: item);
        return const SizedBox.shrink();
      },
    );
  }
}

class _SuggestPersonCard extends StatelessWidget {
  const _SuggestPersonCard({super.key, required this.user, required this.onOpen, required this.onDismissed});

  final User user;
  final VoidCallback onOpen;
  final VoidCallback onDismissed;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        width: 156,
        decoration: BoxDecoration(
          color: Tx.surface1,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Tx.border),
        ),
        child: Stack(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
            child: Column(children: [
              Avatar(user: user, size: 68),
              const SizedBox(height: 10),
              NameLine(user: user, size: 14.5),
              const SizedBox(height: 2),
              Text('@${user.username}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.subtle)),
              const SizedBox(height: 4),
              Text(user.reason ?? '', maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: Tx.body(11.5, color: Tx.muted)),
              const Spacer(),
              FollowButton(user: user, expand: true, height: 34),
            ]),
          ),
          Positioned(
            top: 2,
            right: 2,
            child: IconButton(
              tooltip: tr('No me interesa'),
              visualDensity: VisualDensity.compact,
              icon: Icon(CupertinoIcons.xmark, size: 15, color: Tx.subtle),
              onPressed: () async {
                if (await dismissSuggestion(context, user)) onDismissed();
              },
            ),
          ),
        ]),
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(color: const Color(0xFFE11D48), borderRadius: BorderRadius.circular(6)),
      child: Text(tr('VIVO'), style: Tx.body(9, weight: FontWeight.w800, color: Colors.white)),
    );
  }
}
