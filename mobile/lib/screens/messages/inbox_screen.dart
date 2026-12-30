import 'dart:async';

import 'package:flutter/cupertino.dart';
import '../../widgets/tx_refresh.dart';
import '../../widgets/tx_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/background.dart';
import '../../core/chat_cache.dart';
import '../../core/chat_presence.dart';
import '../../core/events.dart';
import '../../core/inbox_cache.dart';
import '../../core/network.dart';
import '../../core/e2ee.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/private_chats.dart';
import '../../core/routes.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../core/appearance.dart';
import '../../widgets/chat_glass.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_text.dart';
import '../../widgets/logo.dart';
import '../../widgets/message_receipt.dart';
import '../../widgets/skeleton.dart';
import 'chat_screen.dart';
import 'chat_style.dart';
import 'e2ee_screens.dart';
import 'group_screens.dart';
import 'new_message_screen.dart';
import '../../core/pet_model_cache.dart';
import 'pet_streak_ui.dart';
import 'private_chats_screens.dart';

/// Bandeja de chats al estilo Messenger: título grande, personas activas, filtros y grupos.
class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

enum _Filter { all, unread, favorites, groups, streaks, spam }

class _InboxScreenState extends State<InboxScreen> {
  final _search = TextEditingController();
  List<Conversation> _items = [];
  bool _loaded = false;
  bool _loading = false;

  /// La primera vez que se abre la bandeja en la sesión, el skeleton se ve aunque la caché ya tenga chats.
  static bool _sessionSkeletonShown = false;
  bool _skeletonHold = !_sessionSkeletonShown;
  bool get _showSkeleton => !_loaded || _skeletonHold;
  Object? _error;
  _Filter _filter = _Filter.all;
  Timer? _poll;
  Timer? _debounce;
  int _request = 0;
  final Set<int> _selected = {};
  bool _busy = false;
  int _maxPinned = 3;
  VoidCallback? _chatPulseListener;

  String get _term => _search.text.trim();
  bool get _selecting => _selected.isNotEmpty;

  @override
  void initState() {
    super.initState();
    messagesSurfaceDepth.value++;
    if (_skeletonHold) {
      _sessionSkeletonShown = true;
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _skeletonHold = false);
      });
    }
    unawaited(PetModelCache.warmAssets());
    unawaited(_bootstrapInbox());
    final pace = PollPace();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted && pace.due(context, push: BackgroundNotices.instant)) _refresh(silent: true);
    });
    _chatPulseListener = () {
      if (mounted) unawaited(_refresh(silent: true));
    };
    chatPulse.addListener(_chatPulseListener!);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) offerE2ee(context);
    });
  }

  @override
  void dispose() {
    messagesSurfaceDepth.value = (messagesSurfaceDepth.value - 1).clamp(0, 99);
    _poll?.cancel();
    _debounce?.cancel();
    if (_chatPulseListener != null) chatPulse.removeListener(_chatPulseListener!);
    _search.dispose();
    super.dispose();
  }

  Future<void> _bootstrapInbox() async {
    final cached = await InboxCache.load();
    if (cached != null && mounted) {
      setState(() {
        _items = cached;
        _loaded = true;
        _loading = false;
      });
    }
    await _refresh(silent: cached != null);
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!NetworkStatus.instance.online) {
      if (_items.isNotEmpty) {
        if (mounted)
          setState(() {
            _loaded = true;
            _loading = false;
            _error = null;
          });
      }
      return;
    }
    if (silent && _loading) return;
    final id = ++_request;
    _loading = true;
    if (!silent) setState(() => _error = null);
    try {
      final res = await api.get('conversations', {'with_spam': '1', if (_term.isNotEmpty) 'q': _term});
      if (id != _request || !mounted) return;
      final unlock = asStrOrNull(res.meta['private_token']);
      if (unlock != null && unlock.isNotEmpty) {
        _loading = false;
        unawaited(_openPrivate(unlock, res.list.map(Conversation.fromJson).toList()));
        return;
      }
      final items = res.list.map(Conversation.fromJson).toList();
      setState(() {
        _items = items;
        _maxPinned = asInt(res.meta['max_pinned_chats'], _maxPinned);
        _selected.retainAll(_items.map((c) => c.id));
        _loaded = true;
        _error = null;
      });
      await InboxCache.save([for (final e in res.list) Map<String, dynamic>.from(e)]);
      unawaited(_decryptPreviews(items));
      if (silent) context.read<AppState>().refreshCounts();
    } catch (e) {
      if (id == _request && mounted) {
        if (_items.isNotEmpty && e is ApiException && e.status == 0) {
          setState(() => _error = null);
        } else if (!silent) {
          setState(() => _error = e);
        }
      }
    }
    _loading = false;
  }

  /// Descifrado de las vistas previas cifradas (sustituye «Mensaje cifrado»).
  Future<void> _decryptPreviews(List<Conversation> items) async {
    if (!e2ee.ready) return;
    var changed = false;
    for (final c in items) {
      final enc = c.previewE2ee;
      if (enc == null) continue;
      final shown = c.preview;
      if (shown.isNotEmpty && !shown.contains('Mensaje cifrado') && !shown.contains('Encrypted message') && !shown.contains('Mensagem criptografada')) {
        continue;
      }
      final cipher = asStr(enc['ciphertext']);
      final epoch = asInt(enc['epoch']);
      final senderId = asInt(enc['sender_id']);
      if (cipher.isEmpty || epoch < 1 || senderId < 1) continue;
      try {
        final payload = await e2ee.openText(c.id, epoch, senderId, cipher);
        if (payload == null) continue;
        final who = asBool(enc['mine']) ? '${tr('Tú:')} ' : '';
        final text = '$who${payload.summary.replaceAll(RegExp(r'\s+'), ' ')}';
        final short = text.length > 80 ? '${text.substring(0, 79)}…' : text;
        if (c.preview != short) {
          c.preview = short;
          changed = true;
        }
      } catch (_) {}
    }
    if (changed && mounted) setState(() {});
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _refresh();
      if (mounted) setState(() {});
    });
  }

  Future<void> _open(Conversation c) async {
    await ChatCache.prefetchDisk(c.id);
    if (!mounted) return;
    await push(context, ChatScreen(conversationId: c.id, user: c.user, conversation: c));
    _refresh(silent: true);
  }

  /// El buscador recibió el PIN de los chats privados: se borra de la caja y se abren los privados.
  Future<void> _openPrivate(String token, List<Conversation> items) async {
    _debounce?.cancel();
    _search.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    privateChats.unlock(token);
    HapticFeedback.mediumImpact();
    setState(_selected.clear);
    await push(context, PrivateChatsScreen(initial: items));
    privateChats.lock();
    _refresh(silent: true);
  }

  Future<void> _newGroup() async {
    await push(context, const CreateGroupScreen());
    _refresh(silent: true);
  }

  void _composeMenu() {
    actionSheet(context, [
      SheetAction(tr('Nuevo mensaje'), CupertinoIcons.square_pencil, () async {
        await push(context, const NewMessageScreen());
        _refresh(silent: true);
      }),
      SheetAction(tr('Nuevo grupo'), CupertinoIcons.person_3, _newGroup),
      SheetAction(tr('Buscar grupos públicos'), CupertinoIcons.globe, () => push(context, const PublicGroupsScreen())),
      SheetAction(tr('Cifrado de los chats'), CupertinoIcons.lock_shield, () => push(context, const E2eeSettingsScreen())),
    ]);
  }

  // ---- Selección de chats (mantener pulsado) ----

  void _toggleSelect(Conversation c) {
    setState(() => _selected.contains(c.id) ? _selected.remove(c.id) : _selected.add(c.id));
  }

  List<Conversation> get _chosen => _items.where((c) => _selected.contains(c.id)).toList();

  /// Aplica una acción a los chats elegidos (fijar, silenciar, leído, favoritos, vaciar o eliminar).
  Future<void> _bulk(String action) async {
    final chosen = _chosen;
    if (chosen.isEmpty || _busy) return;
    final many = chosen.length > 1;
    if (action == 'pin') {
      final pinnedElsewhere = _items.where((c) => c.pinnedChat && !_selected.contains(c.id)).length;
      if (pinnedElsewhere + chosen.length > _maxPinned) {
        toast(context, tr('Puedes fijar hasta {max} chats. Desfija alguno primero.', {'max': _maxPinned}), error: true);
        return;
      }
    }
    if (action == 'clear' || action == 'delete') {
      final groups = chosen.any((c) => c.isGroup);
      final ok = action == 'clear'
          ? await confirm(
              context,
              many ? tr('¿Vaciar {n} chats?', {'n': chosen.length}) : tr('¿Vaciar este chat?'),
              tr('Se borrarán los mensajes solo para ti; los demás los seguirán viendo.'),
              action: tr('Vaciar'),
              destructive: true,
            )
          : await confirm(
              context,
              many ? tr('¿Eliminar {n} chats?', {'n': chosen.length}) : tr('¿Eliminar este chat?'),
              groups
                  ? tr(
                      'Desaparecerá de tu bandeja y se borrarán sus mensajes solo para ti. Si te vuelven a escribir, aparecerá de nuevo. Seguirás en los grupos; para salir usa «Salir del grupo».')
                  : tr('Desaparecerá de tu bandeja y se borrarán sus mensajes solo para ti. Si te vuelven a escribir, aparecerá de nuevo.'),
              action: tr('Eliminar'),
              destructive: true,
            );
      if (!ok || !mounted) return;
    }
    if (action == 'private') {
      try {
        if (!await ensurePrivatePin(context) || !mounted) return;
      } catch (e) {
        if (mounted) toastError(context, e);
        return;
      }
    }
    setState(() => _busy = true);
    try {
      final ids = chosen.map((c) => c.id).toList();
      final res = await api.post('conversations/bulk', {'ids': ids, 'action': action});
      if (action == 'clear' || action == 'delete') {
        await ChatCache.invalidateMany(ids);
      }
      if (!mounted) return;
      toast(
        context,
        action == 'private' ? tr('Para verlos, escribe tu PIN en el buscador de los chats.') : '${res.map['message'] ?? tr('Listo.')}',
      );
      setState(_selected.clear);
      await _refresh(silent: true);
      if (mounted) context.read<AppState>().refreshCounts();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  List<Conversation> get _inbox => _items.where((c) => !c.spam).toList();

  List<Conversation> get _visible => switch (_filter) {
        _Filter.all => _inbox,
        _Filter.unread => _inbox.where((c) => c.unread > 0).toList(),
        _Filter.favorites => _inbox.where((c) => c.favorite).toList(),
        _Filter.groups => _inbox.where((c) => c.isGroup).toList(),
        _Filter.streaks => _inbox.where((c) => c.hasPetStreak).toList(),
        _Filter.spam => _term.isNotEmpty ? _inbox : _items.where((c) => c.spam).toList(),
      };

  List<Conversation> get _streakChats => _inbox.where((c) => c.hasPetStreak).toList()..sort((a, b) => b.petStreakDays.compareTo(a.petStreakDays));

  Widget _selectionBar() {
    final chosen = _chosen;
    final allPinned = chosen.isNotEmpty && chosen.every((c) => c.pinnedChat);
    final allMuted = chosen.isNotEmpty && chosen.every((c) => c.muted);
    final allFavorite = chosen.isNotEmpty && chosen.every((c) => c.favorite);
    final enabled = chosen.isNotEmpty && !_busy;
    Widget item(IconData icon, String label, String action, {bool danger = false}) => Expanded(
          child: InboxBarAction(icon: icon, label: label, danger: danger, onTap: enabled ? () => _bulk(action) : null),
        );
    return ChatGlass(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      refraction: true,
      original: (child) => GlassStrip(child: child),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: chosen.isNotEmpty && chosen.every((c) => c.spam)
              ? Row(children: [
                  item(CupertinoIcons.tray_arrow_up, tr('No es spam'), 'unspam'),
                  item(CupertinoIcons.text_badge_xmark, tr('Vaciar'), 'clear', danger: true),
                  item(CupertinoIcons.trash, tr('Eliminar'), 'delete', danger: true),
                ])
              : Row(children: [
            item(allPinned ? CupertinoIcons.pin_slash : CupertinoIcons.pin, allPinned ? tr('Desfijar') : tr('Fijar'), allPinned ? 'unpin' : 'pin'),
            item(allMuted ? CupertinoIcons.bell : CupertinoIcons.bell_slash, allMuted ? tr('Reactivar') : tr('Silenciar'), allMuted ? 'unmute' : 'mute'),
            item(CupertinoIcons.checkmark_circle, tr('Leído'), 'read'),
            item(CupertinoIcons.lock, tr('Privado'), 'private'),
            item(allFavorite ? CupertinoIcons.star_slash : CupertinoIcons.star, allFavorite ? tr('Quitar') : tr('Favorito'),
                allFavorite ? 'unfavorite' : 'favorite'),
            item(CupertinoIcons.text_badge_xmark, tr('Vaciar'), 'clear', danger: true),
            item(CupertinoIcons.trash, tr('Eliminar'), 'delete', danger: true),
          ]),
        ),
      ),
    );
  }

  bool _canSeePresence(BuildContext context) => context.select<AppState, bool>((s) => s.me?.setting('show_activity') ?? true);

  @override
  Widget build(BuildContext context) {
    final canSeePresence = _canSeePresence(context);
    final now = DateTime.now();
    final recent = canSeePresence
        ? (_items.where((c) {
            if (c.isGroup || c.spam || !c.available || c.blocked) return false;
            if (c.online) return true;
            final seen = c.lastSeenAt;
            return seen != null && now.difference(seen) < const Duration(hours: 24);
          }).toList()
          ..sort((a, b) {
            if (a.online != b.online) return a.online ? -1 : 1;
            final aa = a.lastSeenAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            final bb = b.lastSeenAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            return bb.compareTo(aa);
          }))
        : <Conversation>[];
    final inbox = _inbox;
    final unread = inbox.where((c) => c.unread > 0).length;
    final visible = _visible;
    final favorites = inbox.where((c) => c.favorite).length;
    final spam = _items.length - inbox.length;
    final canSpam = _selecting && _chosen.every((c) => !c.isGroup && !c.spam && !c.isPrivate);
    final streakChats = _streakChats;
    final streaks = streakChats.length;
    final allSelected = visible.isNotEmpty && visible.every((c) => _selected.contains(c.id));
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        extendBodyBehindAppBar: Appearance.instance.liquidGlass,
        appBar: _selecting
            ? GlassBar(
                liquid: true,
                liquidTitle: true,
                leading: CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  onPressed: () => setState(_selected.clear),
                  child: Icon(CupertinoIcons.xmark, color: Tx.text, size: 24),
                ),
                titleWidget: Text(_selected.length == 1 ? tr('1 seleccionado') : tr('{n} seleccionados', {'n': _selected.length}),
                    style: Tx.display(18, weight: FontWeight.w700)),
                actions: [
                  if (canSpam)
                    IconButton(
                      tooltip: tr('Marcar como spam'),
                      onPressed: _busy ? null : () => _bulk('spam'),
                      icon: Icon(CupertinoIcons.exclamationmark_shield, color: Tx.text, size: 22),
                    ),
                  TextButton(
                    onPressed: () => setState(() {
                      if (allSelected) {
                        _selected.removeAll(visible.map((c) => c.id));
                      } else {
                        _selected.addAll(visible.map((c) => c.id));
                      }
                    }),
                    child: Text(allSelected ? tr('Ninguno') : tr('Seleccionar todos'), style: Tx.body(15, weight: FontWeight.w600, color: Tx.accent)),
                  ),
                ],
              )
            : GlassBar(
                liquid: true,
                titleWidget: Appearance.instance.liquidGlass
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: ChatGlass(
                          radius: 22,
                          refraction: true,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          child: Text(tr('Chats'), maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.display(24, weight: FontWeight.w800)),
                        ),
                      )
                    : Text(tr('Chats'), style: Tx.display(26, weight: FontWeight.w800)),
                actions: [
                  IconButton(onPressed: _newGroup, tooltip: tr('Nuevo grupo'), icon: Icon(CupertinoIcons.person_3_fill, color: Tx.text, size: 26)),
                  IconButton(onPressed: _composeMenu, tooltip: tr('Nuevo'), icon: Icon(CupertinoIcons.square_pencil, color: Tx.text)),
                ],
              ),
        bottomNavigationBar: _selecting ? _selectionBar() : null,
        body: ChatGlassBackground(
          child: Builder(builder: (context) {
          final top = Appearance.instance.liquidGlass ? MediaQuery.paddingOf(context).top : 0.0;
          return TxRefresh(
          onRefresh: _refresh,
          edgeOffset: top,
          child: CustomScrollView(slivers: [
            SliverToBoxAdapter(child: SizedBox(height: top)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: ChatGlass(
                  radius: 22,
                  refraction: true,
                  original: (child) => Container(
                    decoration: BoxDecoration(
                      color: Tx.surface1,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: Tx.border.withAlpha(160)),
                      boxShadow: [BoxShadow(color: Tx.alpha(Colors.black, Tx.isDark ? 40 / 255 : 12 / 255), blurRadius: 12, offset: const Offset(0, 4))],
                    ),
                    child: child,
                  ),
                  child: SizedBox(
                  height: 44,
                  child: Row(children: [
                    const SizedBox(width: 12),
                    Icon(CupertinoIcons.search, color: Tx.subtle, size: 19),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _search,
                        onChanged: _onSearch,
                        textInputAction: TextInputAction.search,
                        style: Tx.body(15.5),
                        decoration: InputDecoration(
                          hintText: tr('Buscar'),
                          hintStyle: Tx.body(15.5, color: _glassSubtle),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                    if (_term.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _search.clear();
                          _onSearch('');
                        },
                        child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10), child: Icon(CupertinoIcons.xmark_circle_fill, color: Tx.subtle, size: 18)),
                      ),
                  ]),
                ),
              ),
              ),
            ),
            if (_term.isEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 124,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                    children: [
                      _ActiveItem(
                        label: tr('Nuevo mensaje'),
                        onTap: () async {
                          await push(context, const NewMessageScreen());
                          _refresh(silent: true);
                        },
                        avatar: Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            gradient: Tx.brand,
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .35), blurRadius: 10, offset: const Offset(0, 4))],
                          ),
                          child: const Icon(CupertinoIcons.square_pencil, color: Colors.white, size: 24),
                        ),
                      ),
                      _ActiveItem(
                        label: tr('Nuevo grupo'),
                        onTap: _newGroup,
                        avatar: ChatGlass(
                          radius: 29,
                          refraction: true,
                          original: (child) => Container(
                            decoration: BoxDecoration(
                              color: Tx.surface2,
                              shape: BoxShape.circle,
                              border: Border.all(color: Tx.border.withAlpha(140)),
                            ),
                            child: child,
                          ),
                          child: SizedBox(
                            width: 58,
                            height: 58,
                            child: Icon(CupertinoIcons.add, color: Tx.text, size: 26),
                          ),
                        ),
                      ),
                      _ActiveItem(
                        label: context.read<AppState>().supportName,
                        subtitle: tr('IA'),
                        onTap: () => openSupportChat(context),
                        avatar: const IxLogo(size: 58, circular: true, glow: true),
                      ),
                      if (_showSkeleton)
                        for (var i = 0; i < 5; i++) const PersonBubbleSkeleton()
                      else
                        for (final c in recent)
                          TweenAnimationBuilder<double>(
                            key: ValueKey('active-${c.id}'),
                            tween: Tween(begin: 0.92, end: 1),
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                            builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
                            child: _ActiveItem(
                              label: c.title.split(' ').first,
                              subtitle: c.online ? null : (c.lastSeenAt != null ? timeAgo(c.lastSeenAt).replaceAll(' ', '').replaceAll('min', 'min') : null),
                              onTap: () => _open(c),
                              avatar: Avatar(user: c.user, size: 58, online: c.online),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            if (_term.isEmpty)
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: _FilterRow(children: [
                    _FilterChip(label: tr('Todos los chats'), selected: _filter == _Filter.all, onTap: () => setState(() => _filter = _Filter.all)),
                    _FilterChip(
                      label: unread > 0 ? tr('No leídos ({n})', {'n': unread}) : tr('No leídos'),
                      selected: _filter == _Filter.unread,
                      onTap: () => setState(() => _filter = _Filter.unread),
                    ),
                    _FilterChip(
                      label: favorites > 0 ? tr('Favoritos ({n})', {'n': favorites}) : tr('Favoritos'),
                      selected: _filter == _Filter.favorites,
                      onTap: () => setState(() => _filter = _Filter.favorites),
                    ),
                    _FilterChip(label: tr('Grupos'), selected: _filter == _Filter.groups, onTap: () => setState(() => _filter = _Filter.groups)),
                    _FilterChip(
                      label: streaks > 0 ? tr('Rachas ({n})', {'n': streaks}) : tr('Rachas'),
                      selected: _filter == _Filter.streaks,
                      onTap: () => setState(() => _filter = _Filter.streaks),
                    ),
                    _FilterChip(
                      label: spam > 0 ? tr('Spam ({n})', {'n': spam}) : tr('Spam'),
                      selected: _filter == _Filter.spam,
                      onTap: () => setState(() => _filter = _Filter.spam),
                    ),
                  ]),
                ),
              ),
            if (_term.isEmpty && _filter == _Filter.spam && spam > 0)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                  child: Text(tr('Estos chats no te avisan. Abre uno y responde, o mantenlo pulsado y toca «No es spam».'),
                      style: Tx.body(12.5, color: Tx.muted, height: 1.4)),
                ),
              ),
            if (_term.isEmpty && _filter == _Filter.all && streakChats.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(CupertinoIcons.flame_fill, size: 16, color: Tx.warning),
                      const SizedBox(width: 6),
                      Text(tr('Rachas activas'), style: Tx.body(13.5, weight: FontWeight.w700)),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => setState(() => _filter = _Filter.streaks),
                        child: Text(tr('Ver todas'), style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.accent)),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 86,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: streakChats.length.clamp(0, 12),
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, i) {
                          final c = streakChats[i];
                          return InkWell(
                            onTap: () => _open(c),
                            borderRadius: BorderRadius.circular(14),
                            child: ChatGlass(
                              radius: 14,
                              backdrop: false,
                              child: Container(
                              width: 148,
                              padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                              decoration: Appearance.instance.liquidGlass ? null : BoxDecoration(
                                color: Tx.surface2,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Tx.alpha(Tx.warning, .35)),
                              ),
                              child: Row(children: [
                                Avatar(user: c.user, size: 40, online: canSeePresence && c.online),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                                    EmojiText(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13, weight: FontWeight.w700)),
                                    const SizedBox(height: 4),
                                    PetStreakChip(
                                      days: c.petStreakDays,
                                      compact: true,
                                      lit: c.petStreakOn || !c.petHatched,
                                      showDays: c.petHatched,
                                    ),
                                  ]),
                                ),
                              ]),
                            ),
                            ),
                          );
                        },
                      ),
                    ),
                  ]),
                ),
              ),
            TxSliverFade(
              state: _error != null && !_loaded ? 'error' : (_showSkeleton ? 'loading' : (visible.isEmpty ? 'empty-$_filter' : 'list-$_filter')),
              sliver: _error != null && !_loaded
              ? SliverFillRemaining(hasScrollBody: false, child: ErrorState(error: _error!, onRetry: _refresh))
            : _showSkeleton
              ? const SliverToBoxAdapter(child: ChatSkeletonList(count: 9))
            : visible.isEmpty
              ? SliverFillRemaining(
                hasScrollBody: false,
                child: _term.isNotEmpty
                    ? EmptyState(
                        icon: CupertinoIcons.search, title: tr('Sin resultados'), message: tr('Ningún chat ni mensaje coincide con «{term}».', {'term': _term}))
                    : _filter == _Filter.spam
                        ? EmptyState(icon: CupertinoIcons.checkmark_shield, title: tr('Sin spam'), message: tr('Aquí aparecerán los chats sospechosos que apartemos por ti.'))
                    : _filter == _Filter.groups
                        ? EmptyState(
                            icon: CupertinoIcons.person_3,
                            title: tr('Sin grupos'),
                            message: tr('Crea un grupo o únete con un enlace de invitación.'),
                            action: GradientButton(label: tr('Nuevo grupo'), icon: CupertinoIcons.person_3, expand: false, onPressed: _newGroup),
                          )
                        : _filter == _Filter.unread
                            ? EmptyState(icon: CupertinoIcons.checkmark_circle, title: tr('Todo leído'), message: tr('No tienes chats sin leer.'))
                            : _filter == _Filter.favorites
                                ? EmptyState(
                                    icon: CupertinoIcons.star,
                                    title: tr('Sin favoritos'),
                                    message: tr('Mantén pulsado un chat y toca «Favorito» para tenerlo a mano aquí.'),
                                  )
                                : _filter == _Filter.streaks
                                    ? EmptyState(
                                        icon: CupertinoIcons.flame_fill,
                                        title: tr('Sin rachas'),
                                        message: tr('Cuando actives una mascota con alguien, el chat aparecerá aquí.'),
                                      )
                                    : EmptyState(
                                        icon: CupertinoIcons.chat_bubble_2,
                                        title: tr('Tu bandeja está vacía'),
                                        message: tr('Escribe a alguien para empezar una conversación.'),
                                        action: GradientButton(
                                          label: tr('Nuevo mensaje'),
                                          icon: CupertinoIcons.square_pencil,
                                          expand: false,
                                          onPressed: () => push(context, const NewMessageScreen()),
                                        ),
                                      ),
              )
            : SliverList.builder(
                itemCount: visible.length,
                itemBuilder: (context, i) {
                  final c = visible[i];
                  return TxEntrance(
                    key: ValueKey('chat-${c.id}'),
                    id: 'chat-${c.id}',
                    index: i < 8 ? i : 0,
                    offset: 10,
                    child: ConversationTile(
                    conversation: c,
                    term: _term,
                    selecting: _selecting,
                    selected: _selected.contains(c.id),
                    onTap: () => _selecting ? _toggleSelect(c) : _open(c),
                    onLongPress: () {
                      HapticFeedback.selectionClick();
                      _toggleSelect(c);
                    },
                    ),
                  );
                },
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 30)),
          ]),
          );
          }),
        ),
      ),
    );
  }
}

class InboxBarAction extends StatelessWidget {
  const InboxBarAction({super.key, required this.icon, required this.label, required this.onTap, this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = onTap == null ? Tx.subtle : (danger ? Tx.danger : Tx.text);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: color, size: 23),
          const SizedBox(height: 3),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(11, weight: FontWeight.w600, color: color)),
        ]),
      ),
    );
  }
}

class _ActiveItem extends StatelessWidget {
  const _ActiveItem({required this.label, required this.avatar, required this.onTap, this.subtitle});

  final String? subtitle;

  final String label;
  final Widget avatar;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 82,
        child: Column(children: [
          avatar,
          const SizedBox(height: 7),
          EmojiText(label, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: Tx.body(11.5, height: 1.15, color: Tx.onGlassMuted)),
          if (subtitle != null && subtitle!.isNotEmpty) Text(subtitle!, maxLines: 1, textAlign: TextAlign.center, style: Tx.body(10, color: _glassSubtle)),
        ]),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: LiquidGlassPress(
        compress: true,
        enabled: Appearance.instance.liquidGlass,
        child: ChatGlass(
          radius: 18,
          tint: selected ? Colors.transparent : null,
          backdrop: false,
          original: (child) => AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? Tx.alpha(Tx.accent, .16) : Tx.surface1,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? Tx.alpha(Tx.accent, .45) : Tx.border.withAlpha(130)),
            ),
            child: child,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(label,
              style: Tx.body(13.5,
                  weight: FontWeight.w600,
                  color: selected ? Tx.accent : (Appearance.instance.liquidGlass ? Tx.onGlassMuted : Tx.muted))),
        ),
        ),
      ),
    );
  }
}

/// Fila de filtros; con vidrio líquido, la selección viaja como una gota.
class _FilterRow extends StatefulWidget {
  const _FilterRow({required this.children});

  final List<_FilterChip> children;

  @override
  State<_FilterRow> createState() => _FilterRowState();
}

class _FilterRowState extends State<_FilterRow> {
  final _stack = GlobalKey();
  final _keys = <GlobalKey>[];
  Rect? _rect;

  void _measure() {
    if (!mounted) return;
    final host = _stack.currentContext?.findRenderObject();
    final i = widget.children.indexWhere((c) => c.selected);
    final chip = i < 0 || i >= _keys.length ? null : _keys[i].currentContext?.findRenderObject();
    Rect? next;
    if (host is RenderBox && chip is RenderBox && host.hasSize && chip.hasSize) {
      final at = chip.localToGlobal(Offset.zero, ancestor: host);
      next = at & Size((chip.size.width - 8).clamp(1.0, double.infinity), chip.size.height);
    }
    if (next != _rect) setState(() => _rect = next);
  }

  @override
  Widget build(BuildContext context) {
    final children = widget.children;
    if (!Appearance.instance.liquidGlass) return Row(children: children);
    while (_keys.length < children.length) {
      _keys.add(GlobalKey());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final rect = _rect;
    final above = Appearance.instance.highContrast;
    final drop = rect == null
        ? null
        : LiquidDroplet(
            rect: rect,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Tx.alpha(Tx.accent, Tx.isDark ? .30 : .20), Tx.alpha(Tx.brandColors.secondary, Tx.isDark ? .20 : .12)],
                  ),
                  border: Border.all(color: Tx.alpha(Tx.accent, .35)),
                ),
              ),
            ),
          );
    return Stack(key: _stack, clipBehavior: Clip.none, children: [
      if (drop != null && !above) drop,
      Row(children: [for (var i = 0; i < children.length; i++) KeyedSubtree(key: _keys[i], child: children[i])]),
      if (drop != null && above) drop,
    ]);
  }
}

class ConversationTile extends StatelessWidget {
  const ConversationTile({
    super.key,
    required this.conversation,
    required this.term,
    required this.onTap,
    required this.onLongPress,
    this.selecting = false,
    this.selected = false,
  });

  final Conversation conversation;
  final String term;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final bool selecting;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    final unread = c.unread > 0 && !c.muted;
    final match = term.isNotEmpty ? c.searchMatch : null;
    final preview = c.blocked ? tr('No disponible') : (c.preview.isEmpty ? (c.isGroup ? tr('Grupo creado') : tr('Empieza la conversación')) : c.preview);
    final textColor = unread ? Tx.text : Tx.onGlassMuted;
    final accent = ChatPalette.of(c.theme).accent;
    final timeLabel = c.lastMessageAt != null ? timeAgo(c.lastMessageAt) : '';
    final receipt = outgoingReceiptFor(
      isGroup: c.isGroup,
      lastMessageMine: c.lastMessageMine,
      lastMessageId: c.lastMessageId,
      partnerLastReadId: c.partnerLastReadId,
      partnerLastDeliveredId: c.partnerLastDeliveredId,
    );
    final showReceipt = receipt != OutgoingReceipt.none && match == null && !c.typing;
    final canSeePresence = context.select<AppState, bool>((s) => s.me?.setting('show_activity') ?? true);
    final isIx = !c.isGroup && (c.ixChat || isIxAccount(c.user.username, supportUsername: context.read<AppState>().supportUsername));
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: Appearance.instance.liquidGlass ? 4 : 2),
      child: ChatGlass(
        radius: 20,
        backdrop: false,
        tint: selected ? Tx.alpha(Tx.accent, .20) : (unread ? Tx.alpha(accent, .12) : null),
        child: Material(
        color: Appearance.instance.liquidGlass ? Colors.transparent : (selected ? Tx.alpha(Tx.accent, .14) : (unread ? Tx.alpha(accent, .09) : Colors.transparent)),
        borderRadius: BorderRadius.circular(Appearance.instance.liquidGlass ? 20 : 16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 160),
                child: selecting
                    ? Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Icon(
                          selected ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                          color: selected ? Tx.accent : Tx.subtle,
                          size: 24,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              ChatAvatar(
                conversation: c,
                size: 56,
                online: canSeePresence && c.online,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                      child:
                          EmojiText(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(16, weight: unread ? FontWeight.w800 : FontWeight.w600)),
                    ),
                    if ((!c.isGroup && c.user.isVerified) || (c.isGroup && (c.group?.isVerified ?? false))) ...[const SizedBox(width: 4), const VerifiedBadge(size: 14)],
                    if (isIx) ...[const SizedBox(width: 5), const IxBadge(compact: true)],
                    if (c.e2ee) ...[const SizedBox(width: 4), Icon(CupertinoIcons.lock_fill, size: 11, color: Tx.subtle)],
                    if (c.favorite) ...[const SizedBox(width: 4), const Icon(CupertinoIcons.star_fill, size: 12, color: Color(0xFFFBBF24))],
                  ]),
                  const SizedBox(height: 4),
                  if (match != null)
                    Row(children: [
                      Icon(CupertinoIcons.search, size: 13, color: Tx.accent),
                      const SizedBox(width: 4),
                      Expanded(child: Text(match, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13.5, color: Tx.text))),
                    ])
                  else if (c.typing)
                    Text(tr('escribiendo…'), maxLines: 1, style: Tx.body(13.5, weight: FontWeight.w700, color: accent))
                  else
                    Row(children: [
                      if (showReceipt) ...[
                        MessageReceiptIcon(
                          receipt: receipt,
                          partner: !c.isGroup ? c.user : null,
                          size: 15,
                          color: textColor,
                          muted: textColor.withAlpha(185),
                        ),
                        const SizedBox(width: 4),
                      ],
                      if (c.disappearSeconds > 0) ...[Icon(CupertinoIcons.timer, size: 12, color: textColor), const SizedBox(width: 4)],
                      Expanded(
                        child: TxEmojiText(
                          preview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Tx.body(13.5, color: textColor, weight: unread ? FontWeight.w600 : FontWeight.w400, height: 1.25),
                        ),
                      ),
                    ]),
                ]),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                if (timeLabel.isNotEmpty)
                  Text(timeLabel, style: Tx.body(11.5, weight: unread ? FontWeight.w700 : FontWeight.w500, color: unread ? accent : _glassSubtle)),
                if (c.showPetStreakChip) ...[
                  const SizedBox(height: 6),
                  PetStreakChip(
                    days: c.petStreakDays <= 0 ? 1 : c.petStreakDays,
                    compact: true,
                    lit: c.petStreakOn,
                  ),
                ],
                if (c.pinnedChat) ...[
                  const SizedBox(height: 6),
                  Icon(CupertinoIcons.pin_fill, size: 14, color: Tx.subtle),
                ],
                if (c.muted) ...[
                  const SizedBox(height: 6),
                  Icon(CupertinoIcons.bell_slash_fill, size: 15, color: Tx.subtle),
                ] else if (c.unread > 0) ...[
                  const SizedBox(height: 6),
                  Container(
                    constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(gradient: ChatPalette.of(c.theme).gradient, borderRadius: BorderRadius.circular(10)),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: TxCounter(
                        c.unread > 99 ? '99+' : '${c.unread}',
                        style: Tx.body(11, weight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ]),
            ]),
          ),
        ),
        ),
      ),
    );
  }
}

Color get _glassSubtle => Appearance.instance.liquidGlass ? Tx.muted : Tx.subtle;
