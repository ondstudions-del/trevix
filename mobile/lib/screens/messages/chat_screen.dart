import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api.dart';
import '../../core/audio.dart';
import '../../core/chat_cache.dart';
import '../../core/chat_presence.dart';
import '../../core/chat_sender.dart';
import '../../core/network.dart';
import '../../core/device.dart';
import '../../core/livekit_api.dart';
import '../../core/livekit_nav.dart';
import '../../core/e2ee.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/private_chats.dart';
import '../../core/push.dart';
import '../../core/routes.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/chat_reactions_anim.dart';
import '../../widgets/chat_wallpaper.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_picker.dart';
import '../../widgets/gift_banner.dart';
import '../../widgets/gif_picker.dart';
import '../../widgets/logo.dart';
import '../../widgets/song_chip.dart';
import '../../widgets/report_sheet.dart';
import '../wallet/gifts_screen.dart';
import 'chat_bubble.dart';
import 'chat_info_screen.dart';
import 'chat_search_screen.dart';
import 'chat_style.dart';
import 'chat_video.dart';
import 'e2ee_screens.dart';
import 'forward_screen.dart';
import 'message_info_screen.dart';
import 'photo_editor.dart';
import 'private_chats_screens.dart';
import 'quick_reactions_sheet.dart';
import 'view_once_viewer.dart';
import '../../core/pet_assets.dart';
import '../../core/pet_emote_assets.dart';
import '../../core/pet_emote_motions.dart';
import '../../core/pet_model_cache.dart';
import '../../models/pet_emote.dart';
import '../../models/pet_streak.dart';
import '../../widgets/pet_emote_overlay.dart';
import 'pet_streak_ui.dart';

/// Conversación privada o de grupo. Sin [conversationId], el primer mensaje abre la conversación con [user].
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.conversationId, this.user, this.conversation});

  final int? conversationId;
  final User? user;

  /// Datos que ya se tienen (bandeja), para pintar la cabecera mientras carga.
  final Conversation? conversation;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  late int? _id = widget.conversationId ?? widget.conversation?.id;
  late Conversation? _conversation = widget.conversation;
  final List<Message> _messages = [];

  /// Textos enviados que el servidor aún no confirmó (ids negativos, fuera de [_messages] para no alterar el sondeo).
  final List<Message> _pending = [];
  int _pendingSeq = 0;
  Future<void> _sendQueue = Future.value();
  Map<String, dynamic>? _older;
  bool _loading = true;
  bool _loadingOlder = false;
  Object? _error;
  int _seenId = 0;
  bool _online = false;
  Timer? _poll;
  Timer? _expiry;
  bool _polling = false;
  String _since = '';

  /// Chat privado abierto desde fuera de los chats privados (aviso, perfil): se pidió el PIN aquí y al salir se bloquea.
  bool _askedPin = false;
  bool _unlockedHere = false;

  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  Gif? _gif;
  Message? _replyTo;
  bool _sending = false;
  bool _locating = false;
  bool _typing = false;
  DateTime? _typingSent;
  List<String> _othersTyping = const [];

  final Map<int, GlobalKey> _keys = {};
  int? _highlight;
  int _pinIndex = 0;
  final Set<int> _bubbleEntrance = {};

  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  DateTime? _recordStart;
  Timer? _recordTimer;
  int _recordSeconds = 0;
  String? _voicePath;
  int _voiceSeconds = 0;
  bool _voiceOnce = false;

  PetStreak? _pet;
  int _petStreakAnimAt = 0;
  bool _petStreakAnim = false;
  bool _petTipsDismissed = false;
  // La X de la barra de ideas de la mascota la quita para siempre (se recuerda en el dispositivo).
  static const _petTipsDismissedKey = 'pet_tips_bar_dismissed';

  bool _ixAwaitingReply = false;
  Timer? _ixTimeout;
  final List<Timer> _ixPollTimers = [];

  User? get _user => _conversation?.user ?? widget.user;
  ChatOptions get _options => _conversation?.options ?? ChatOptions();
  String get _partnerName => _conversation?.title ?? _user?.displayName ?? '';
  bool get _isGroup => _conversation?.isGroup ?? false;
  bool get _isIxChat => !_isGroup && isIxAccount(_user?.username, supportUsername: context.read<AppState>().supportUsername);
  bool get _canWrite => _conversation?.blockedReason == null;
  ChatPalette get _palette => ChatPalette.of(_conversation?.theme);
  int get _myId => context.read<AppState>().me?.user.id ?? 0;

  void _applyPartnerPresence(Conversation c, {bool? serverOnline, DateTime? lastSeenAt}) {
    if (lastSeenAt != null) c.lastSeenAt = lastSeenAt;
    final see = context.read<AppState>().me?.setting('show_activity') ?? true;
    if (!see) {
      c.online = false;
      _online = false;
      return;
    }
    final flag = serverOnline ?? c.online;
    c.online = ChatPresence.resolveOnline(
      isGroup: c.isGroup,
      available: c.available,
      serverOnline: flag,
      lastSeenAt: c.lastSeenAt,
    );
    _online = c.online;
  }

  /// El chat tiene mensajes cifrados y este teléfono aún no tiene la clave.
  bool get _locked => !e2ee.ready && ((_conversation?.e2ee ?? false) || _messages.any((m) => m.encrypted));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(SharedPreferences.getInstance().then((p) {
      if (mounted && p.getBool(_petTipsDismissedKey) == true) setState(() => _petTipsDismissed = true);
    }));
    _input.addListener(() {
      final typing = _input.text.trim().isNotEmpty;
      if (typing != _typing) setState(() => _typing = typing);
      _signalTyping(typing);
    });
    _focus.addListener(() {
      if (mounted) setState(() {});
    });
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.extentAfter < 300) _loadOlder();
    });
    _expiry = Timer.periodic(const Duration(seconds: 10), (_) => _dropExpired());
    if (_id != null) {
      AndroidPush.activeChat(_id!);
      final seed = widget.conversation;
      if (seed != null) {
        _conversation = seed;
        _applyPartnerPresence(seed);
        _loading = ChatCache.peek(_id!) == null;
      }
      unawaited(ChatCache.prefetchDisk(_id!));
      final cached = ChatCache.peek(_id!);
      if (cached != null) {
        _applyCache(cached);
        unawaited(_load(revalidate: true));
      } else {
        unawaited(_bootstrapChat());
      }
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    if (_id != null) AndroidPush.activeChat(0);
    _signalTyping(false);
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _cancelIxTimers();
    _persistCache();
    _expiry?.cancel();
    _recordTimer?.cancel();
    if (_recording) _recorder.cancel();
    _recorder.dispose();
    _deleteVoiceFile();
    songPlayer.stop('voice-draft');
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    if (_unlockedHere) privateChats.lock();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      _pollOnce();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();
      _signalTyping(false);
      if (_recording) _stopRecording();
    }
  }

  /// Mientras alguien escribe se consulta más seguido para que «escribiendo…» y su mensaje lleguen antes.
  void _startPolling() {
    _poll?.cancel();
    if (_id == null) return;
    _poll = Timer.periodic(Duration(milliseconds: (_othersTyping.isEmpty && !_ixAwaitingReply) ? 2500 : 1400), (_) => _pollOnce());
  }

  void _cancelIxTimers() {
    _ixTimeout?.cancel();
    _ixTimeout = null;
    for (final t in _ixPollTimers) {
      t.cancel();
    }
    _ixPollTimers.clear();
  }

  void _triggerIxThinking() {
    if (!_isIxChat || !mounted) return;
    _cancelIxTimers();
    setState(() => _ixAwaitingReply = true);
    for (final ms in const [1300, 2700, 4400, 6800]) {
      _ixPollTimers.add(Timer(Duration(milliseconds: ms), () {
        if (mounted && _ixAwaitingReply) unawaited(_pollOnce());
      }));
    }
    _ixTimeout = Timer(const Duration(seconds: 26), () {
      if (mounted && _ixAwaitingReply) setState(() => _ixAwaitingReply = false);
    });
  }

  void _sendIxPrompt(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !_canWrite) return;
    HapticFeedback.selectionClick();
    _sendOptimistic(trimmed);
  }

  /// Avisa que escribes (como mucho cada 3 s; el servidor lo olvida a los 6 s) o que dejaste de hacerlo.
  void _signalTyping(bool typing) {
    final id = _id;
    if (id == null) return;
    final now = DateTime.now();
    if (typing) {
      final sent = _typingSent;
      if (!_canWrite || (sent != null && now.difference(sent) < const Duration(seconds: 3))) return;
      _typingSent = now;
    } else {
      if (_typingSent == null) return;
      _typingSent = null;
    }
    () async {
      try {
        await api.post('conversations/$id/typing', {'typing': typing});
      } catch (_) {}
    }();
  }

  void _applyCache(ChatCacheEntry cached) {
    setState(() {
      _conversation = cached.conversation;
      _applyPartnerPresence(cached.conversation);
      _messages
        ..clear()
        ..addAll(cached.messages);
      _older = cached.older;
      _seenId = cached.seenId;
      _since = cached.since;
      _loading = false;
      _error = null;
    });
    _decrypt([...cached.messages, ...cached.conversation.pinned]);
    _startPolling();
  }

  void _persistCache() {
    final id = _id;
    final c = _conversation;
    if (id == null || c == null || _messages.isEmpty) return;
    ChatCache.save(
      conversationId: id,
      conversation: c,
      messages: _messages,
      older: _older,
      since: _since,
      seenId: _seenId,
    );
  }

  Future<void> _bootstrapChat() async {
    final id = _id;
    if (id == null) return;
    final disk = await ChatCache.loadDisk(id);
    if (disk != null && mounted) {
      _applyCache(disk);
      if (NetworkStatus.instance.online) unawaited(_load(revalidate: true));
      return;
    }
    await _load();
  }

  Future<void> _load({bool revalidate = false}) async {
    if (!NetworkStatus.instance.online) {
      final disk = _id == null ? null : await ChatCache.loadDisk(_id!);
      if (disk != null && mounted) {
        _applyCache(disk);
        return;
      }
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final uid = _myId;
      if (e2ee.status == null && uid > 0) {
        unawaited(e2ee.load(uid).then((_) {}, onError: (_) {}));
      }
      final results = await Future.wait([
        api.get('conversations/$_id'),
        api.get('conversations/$_id/messages', {'read': 1}),
      ]);
      if (!mounted) return;
      final conv = Conversation.fromJson(results[0].map);
      final history = results[1];
      final list = history.list.map(Message.fromJson).where((m) => !m.expired).toList();
      setState(() {
        _mergePetState(results[0].map['pet']);
        _conversation = conv;
        _applyPartnerPresence(conv);
        // Siempre sustituir con lo del servidor: tras «Vaciar» la lista puede quedar vacía
        // y no debe conservarse la caché local (antes solo actualizaba si llegaban ≥ mensajes).
        _messages
          ..clear()
          ..addAll(list);
        _older = history.next;
        _seenId = asInt(history.meta['seen_id'], conv.partnerLastReadId);
        _since = asStr(history.meta['now']);
        _loading = false;
        _error = null;
      });
      _decrypt([...list, ...conv.pinned]);
      _persistCache();
      unawaited(ChatCache.saveFromApi(
        conversationId: _id!,
        conversation: results[0].map,
        messages: history.list,
        older: history.next,
        since: asStr(history.meta['now']),
        seenId: asInt(history.meta['seen_id'], conv.partnerLastReadId),
      ));
      _startPolling();
      if (mounted) context.read<AppState>().refreshCounts();
    } catch (e) {
      if (e is ApiException && e.code == 'private_locked' && mounted) return _privateLocked();
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  /// El chat es privado y está bloqueado: la primera vez pide el PIN; si no se escribe (o se bloqueó mientras estaba
  /// abierto) se cierra sin mostrar nada.
  Future<void> _privateLocked() async {
    _poll?.cancel();
    if (_askedPin) {
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    _askedPin = true;
    if (await unlockPrivateChats(context, message: tr('Este chat es privado. Escribe tu PIN para abrirlo.'))) {
      _unlockedHere = true;
      if (mounted) return _load();
      return;
    }
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _reloadConversation() async {
    if (_id == null) return;
    try {
      final res = await api.get('conversations/$_id');
      if (!mounted) return;
      final conv = Conversation.fromJson(res.map);
      setState(() {
        _mergePetState(res.map['pet']);
        _conversation = conv;
      });
      _decrypt(conv.pinned);
    } catch (_) {}
  }

  void _mergePetState(dynamic raw) {
    // Solo limpia en grupos. Si la conversación aún no cargó, no borres el pet.
    if (raw is! Map || _conversation?.isGroup == true) {
      _pet = null;
      return;
    }
    final next = PetStreak.fromJson(asMap(raw));
    if (next.status == 'none' || next.isDeclined) {
      _pet = null;
      return;
    }
    final firstLoad = _pet == null;
    final prev = _pet?.streakDays ?? 0;
    final prevStage = _pet?.stage;
    _pet = next;
    if (next.isInvite || next.showPet) {
      unawaited(PetAssets.ensureLatest());
    }
    if (firstLoad) {
      // Primera carga del chat: anclar la racha actual sin celebrar.
      _petStreakAnimAt = next.streakDays;
      return;
    }
    final streakUp = next.streakDays > prev && next.streakDays > _petStreakAnimAt;
    final hatched = prevStage == 'egg' && next.stage == 'baby';
    if (hatched) unawaited(PetModelCache.ensureBabyReady());
    if (streakUp || hatched) {
      _petStreakAnim = true;
      if (streakUp) _petStreakAnimAt = next.streakDays;
    }
  }

  void _applyPet(dynamic raw) {
    if (!mounted) return;
    setState(() => _mergePetState(raw));
  }

  Future<void> _acceptPet() async {
    if (_id == null) return;
    try {
      final res = await api.post('conversations/$_id/pet/accept');
      _applyPet(res.map['pet']);
      unawaited(PetAssets.ensureLatest());
      if (mounted) toast(context, tr('¡Genial! Cuiden el huevo juntos.'));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _declinePet() async {
    if (_id == null) return;
    try {
      final res = await api.post('conversations/$_id/pet/decline');
      _applyPet(res.map['pet']);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  void _openPetPanel() {
    final id = _id;
    final pet = _pet;
    if (id == null || pet == null) return;
    openPetStreakSheet(
      context,
      conversationId: id,
      pet: pet,
      partnerName: _partnerName,
      onUpdated: _reloadConversation,
    );
  }

  /// Descifra los mensajes (y las respuestas citadas) que aún no lo están.
  Future<void> _decrypt(Iterable<Message> list) async {
    final id = _id;
    if (id == null || !e2ee.ready) return;
    var changed = false;
    for (final m in list.toList()) {
      final c = m.cipher;
      if (c != null && m.payload == null && !m.undecryptable) {
        final p = await e2ee.open(id, m.id, c.epoch, m.senderId ?? 0, c.ciphertext);
        if (p != null) {
          m.payload = p;
        } else {
          m.undecryptable = true;
        }
        changed = true;
      }
      final r = m.reply;
      final rc = r?.cipher;
      if (r != null && rc != null && const {'Mensaje cifrado', 'Encrypted message'}.contains(r.text)) {
        final p = await e2ee.open(id, r.id, rc.epoch, r.senderId ?? (r.isMine ? _myId : 0), rc.ciphertext);
        if (p != null) {
          r.text = p.summary;
          changed = true;
        }
      }
    }
    if (changed && mounted) setState(() {});
  }

  Future<void> _unlock() async {
    if (await ensureE2ee(context) && mounted) {
      for (final m in _messages) {
        m.undecryptable = false;
      }
      setState(() {});
      _decrypt([..._messages, ...?_conversation?.pinned]);
    }
  }

  Future<void> _loadOlder() async {
    if (!NetworkStatus.instance.online) return;
    final older = _older;
    if (older == null || _loadingOlder || _id == null) return;
    _loadingOlder = true;
    try {
      final res = await api.get('conversations/$_id/messages', older);
      if (mounted) {
        final known = _messages.map((m) => m.id).toSet();
        final list = res.list.map(Message.fromJson).where((m) => !known.contains(m.id) && !m.expired).toList();
        setState(() {
          _messages.insertAll(0, list);
          _older = res.next;
        });
        _decrypt(list);
        _persistCache();
      }
    } catch (_) {}
    _loadingOlder = false;
  }

  Future<void> _pollOnce() async {
    if (_polling || _id == null || !mounted || !NetworkStatus.instance.online) return;
    _polling = true;
    try {
      final last = _messages.isEmpty ? 0 : _messages.last.id;
      final first = _messages.isEmpty ? 0 : _messages.first.id;
      final res = await api.get('conversations/$_id/messages', {
        'after': last,
        'from': first,
        'read': 1,
        if (_since.isNotEmpty) 'since': _since,
      });
      if (!mounted) return;
      final fresh = res.list.map(Message.fromJson).where((m) => !_messages.any((x) => x.id == m.id)).toList();
      final deleted = res.meta['deleted'] is List ? (res.meta['deleted'] as List).map((e) => asInt(e)).toSet() : <int>{};
      final updated = {for (final m in asList(res.meta['updated'], Message.fromJson)) m.id: m};
      final pinned = asList(res.meta['pinned'], Message.fromJson);
      final c = _conversation;
      final keyChanged = c != null && asInt(res.meta['key_epoch'], c.keyEpoch) != c.keyEpoch;
      final typing = res.meta['typing'] is List ? (res.meta['typing'] as List).map((e) => asStr(e)).where((n) => n.isNotEmpty).toList() : <String>[];
      final typingChanged = typing.isEmpty != _othersTyping.isEmpty;
      setState(() {
        _othersTyping = typing;
        if (fresh.any((m) => !m.isMine)) {
          _ixAwaitingReply = false;
          _cancelIxTimers();
        }
        _messages.addAll(fresh);
        for (final m in _messages) {
          final change = updated[m.id];
          if (change != null) m.updateFrom(change);
          if (deleted.contains(m.id) && !m.deleted) m.markDeleted();
        }
        final pinnedIds = pinned.map((m) => m.id).toSet();
        for (final m in _messages) {
          m.pinned = pinnedIds.contains(m.id);
        }
        if (c != null) {
          c.pinned = pinned;
          if (res.meta.containsKey('disappear_seconds')) c.disappearSeconds = asInt(res.meta['disappear_seconds']);
          if (res.meta['theme'] is String) c.theme = res.meta['theme'] as String;
          if (res.meta['wallpaper'] is String) c.wallpaper = res.meta['wallpaper'] as String;
          if (res.meta.containsKey('e2ee')) c.e2ee = asBool(res.meta['e2ee']);
          c.keyEpoch = asInt(res.meta['key_epoch'], c.keyEpoch);
          if (res.meta['read_states'] is List) c.readStates = asList(res.meta['read_states'], ReadState.fromJson);
        }
        _seenId = asInt(res.meta['seen_id'], _seenId);
        if (c != null) {
          _applyPartnerPresence(c, serverOnline: asBool(res.meta['online']), lastSeenAt: asDate(res.meta['last_seen_at']));
        }
        _mergePetState(res.meta['pet']);
        final now = asStr(res.meta['now']);
        if (now.isNotEmpty) _since = now;
      });
      if (keyChanged) e2ee.invalidate(_id!);
      if (typingChanged) _startPolling();
      _decrypt([...fresh, ...pinned]);
      _persistCache();
      if (fresh.any((m) => !m.isMine)) HapticFeedback.selectionClick();
      if (fresh.any((m) => m.isSystem) && _isGroup) _reloadConversation();
      final giftIn = fresh.where((m) => !m.isMine && m.gift != null && m.context == 'gift').toList();
      if (giftIn.isNotEmpty && mounted) {
        final m = giftIn.last;
        final g = m.gift!;
        final from = m.sender?.displayName ?? tr('Alguien');
        unawaited(showGiftBanner(
          context,
          title: tr('{name} te envió {gift}', {'name': from, 'gift': g.title}),
          subtitle: tr('Un detalle pensado para ti. ¡Disfrútalo!'),
          gift: GiftItem(id: 0, name: g.title, kind: g.kind, mediaUrl: g.url, width: g.width, height: g.height, price: m.giftPrice),
          priceLabel: m.giftPrice?.formatted,
          received: true,
        ));
      }
      final emoteIn = fresh.where((m) => !m.isMine && m.context == 'pet_emote' && m.gif != null).toList();
      if (emoteIn.isNotEmpty && mounted) {
        final m = emoteIn.last;
        final g = m.gif!;
        unawaited(PetEmoteAssets.ensureKey(g.id));
        final pack = PetEmoteAssets.itemForKey(g.id)?.pack;
        final clip = g.animation ??
            PetEmoteMotions.parseClipFromGif(kind: g.kind, url: g.url) ??
            PetEmoteMotions.clipFor(pack: pack, motionId: g.motion);
        unawaited(showPetEmoteOverlay(
          context,
          messageId: m.id,
          emoteKey: g.id,
          title: g.title.isNotEmpty ? g.title : tr('Emote'),
          received: true,
          animationName: clip,
          motionId: g.motion,
          pack: pack,
        ));
      }
    } on ApiException catch (e) {
      if (e.code == 'private_locked' && mounted) _privateLocked();
    } catch (_) {}
    _polling = false;
  }

  void _dropExpired() {
    if (!mounted || !_messages.any((m) => m.expired)) return;
    setState(() => _messages.removeWhere((m) => m.expired));
  }

  // ---------- Saltar a un mensaje (búsqueda, respuestas y fijados) ----------

  GlobalKey _keyFor(int id) => _keys.putIfAbsent(id, () => GlobalKey());

  Future<void> _jumpTo(int id) async {
    if (_id == null) return;
    if (!_messages.any((m) => m.id == id)) {
      try {
        final res = await api.get('conversations/$_id/messages', {'around': id});
        if (!mounted) return;
        final list = res.list.map(Message.fromJson).where((m) => !m.expired).toList();
        if (!list.any((m) => m.id == id)) {
          toast(context, tr('Ese mensaje ya no está disponible.'), error: true);
          return;
        }
        setState(() {
          _messages
            ..clear()
            ..addAll(list);
          _older = res.next;
        });
        _decrypt(list);
        await WidgetsBinding.instance.endOfFrame;
      } catch (e) {
        if (mounted) toastError(context, e);
        return;
      }
    }
    if (!mounted) return;
    setState(() => _highlight = id);
    await _ensureVisible(id);
    Future.delayed(const Duration(milliseconds: 1800), () {
      if (mounted && _highlight == id) setState(() => _highlight = null);
    });
  }

  Future<void> _ensureVisible(int id) async {
    if (!_scroll.hasClients) return;
    final key = _keyFor(id);
    if (key.currentContext == null) {
      _scroll.jumpTo(0);
      await WidgetsBinding.instance.endOfFrame;
    }
    for (var i = 0; i < 80 && key.currentContext == null && _scroll.hasClients; i++) {
      final pos = _scroll.position;
      if (pos.pixels >= pos.maxScrollExtent) break;
      _scroll.jumpTo(math.min(pos.pixels + pos.viewportDimension * .7, pos.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
    }
    final ctx = key.currentContext;
    if (ctx != null && ctx.mounted) {
      await Scrollable.ensureVisible(ctx, alignment: .5, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
    }
  }

  // ---------- Adjuntos ----------

  Future<void> _pickPhoto(ImageSource source) async {
    XFile? file;
    try {
      file = await ImagePicker().pickImage(source: source, imageQuality: 90, maxWidth: 2000);
    } catch (_) {
      if (mounted) {
        toast(context,
            source == ImageSource.camera ? tr('No se pudo abrir la cámara. Revisa el permiso.') : tr('No se pudo abrir la galería. Revisa el permiso de Fotos.'),
            error: true);
      }
      return;
    }
    if (file == null || !mounted) return;
    final edited = await editPhoto(context, file.path, viewSeconds: _options.viewSeconds, stickers: context.read<AppState>().feature('gifs'));
    if (edited == null || !mounted) return;
    await _deliver(
        Outgoing(text: edited.viewSeconds == null ? edited.caption : '', imagePath: edited.path, viewSeconds: edited.viewSeconds, replyTo: _replyTo?.id));
  }

  Future<void> _pickVideo(ImageSource source) async {
    XFile? file;
    try {
      file = await ImagePicker().pickVideo(
        source: source,
        maxDuration: source == ImageSource.camera ? const Duration(seconds: chatVideoMaxSeconds) : null,
      );
    } catch (_) {
      if (mounted) {
        toast(context,
            source == ImageSource.camera ? tr('No se pudo abrir la cámara. Revisa el permiso.') : tr('No se pudo abrir la galería. Revisa el permiso de Fotos.'),
            error: true);
      }
      return;
    }
    if (file == null || !mounted) return;
    final video = await prepareVideo(context, file.path, viewSeconds: _options.viewSeconds);
    if (video == null || !mounted) return;
    try {
      await _deliver(Outgoing(
        text: video.caption,
        videoPath: video.path,
        videoSeconds: video.seconds,
        videoWidth: video.width,
        videoHeight: video.height,
        posterPath: video.poster,
        viewSeconds: video.viewSeconds,
        replyTo: _replyTo?.id,
      ));
    } finally {
      final poster = video.poster;
      if (poster != null) {
        try {
          await File(poster).delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _pickGif() async {
    final gif = await pickGif(context, kind: 'favorites');
    if (gif != null && mounted) setState(() => _gif = gif);
  }

  Future<void> _pickEmoji() async {
    final allowStickers = context.read<AppState>().feature('gifs');
    final pick = await pickChatKeyboard(
      context,
      pet: _pet,
      allowPet: !_isGroup && _id != null,
      allowStickers: allowStickers,
    );
    if (pick == null || !mounted) return;
    if (pick.petInvite) {
      await _invitePet();
      return;
    }
    if (pick.isPetEmote) {
      await _sendPetEmote(pick.petEmoteKey!, motion: pick.petEmoteMotion);
      return;
    }
    if (pick.gif != null) {
      setState(() => _gif = pick.gif);
      return;
    }
    final emoji = pick.emoji;
    if (emoji == null) return;
    final sel = _input.selection;
    final text = _input.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    _input.value = TextEditingValue(text: text.replaceRange(start, end, emoji), selection: TextSelection.collapsed(offset: start + emoji.length));
  }

  Future<void> _sendPetEmote(String key, {String? motion}) async {
    final cid = _id;
    if (cid == null || key.isEmpty) return;
    PetEmoteItem? item = PetEmoteAssets.itemForKey(key);
    try {
      item ??= (await PetEmoteAssets.fetchCatalog()).emotes.where((e) => e.key == key).firstOrNull;
    } catch (_) {}
    if (item == null) {
      if (mounted) toast(context, tr('Ese emote no está disponible.'), error: true);
      return;
    }
    var motionId = motion;
    if (!item.canSend && !item.free) {
      final price = item.price?.formatted ?? Money.local(50).formatted;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Tx.surface1,
          title: Text(tr('Desbloquear emote'), style: Tx.body(18, weight: FontWeight.w700)),
          content: Text(
            tr('Desbloquea «{name}» por {price} desde tu monedero (pago único).', {'name': item!.name, 'price': price}),
            style: Tx.body(14, color: Tx.muted, height: 1.35),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancelar'))),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Desbloquear y enviar'), style: TextStyle(color: Tx.accent, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      if (motionId == null || motionId.isEmpty) {
        final picked = await showPetEmoteMotionPicker(context, item);
        if (picked == null || !mounted) return;
        motionId = picked.id;
      }
    }
    motionId ??= PetEmoteMotions.defaultForPack(item.pack).id;
    final motionMeta = PetEmoteMotions.byId(item.pack, motionId) ?? PetEmoteMotions.defaultForPack(item.pack);
    try {
      final res = await api.post('conversations/$cid/pet/emote', {'key': key, 'motion': motionId});
      if (!mounted) return;
      if (res.map['unlocked'] == true) {
        unawaited(PetEmoteAssets.fetchCatalog(force: true));
      }
      final msg = res.map['message'] is Map ? Message.fromJson(asMap(res.map['message'])) : null;
      if (msg != null) {
        setState(() {
          _messages.removeWhere((m) => m.id == msg.id);
          _messages.add(msg);
          _messages.sort((a, b) => a.id.compareTo(b.id));
        });
        unawaited(PetEmoteAssets.ensureKey(key));
        if (mounted) {
          unawaited(showPetEmoteOverlay(
            context,
            messageId: msg.id,
            emoteKey: key,
            title: '${item.name} · ${motionMeta.label}',
            animationName: motionMeta.clip,
            motionId: motionMeta.id,
            pack: item.pack,
          ));
        }
      } else {
        await _pollOnce();
      }
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _invitePet() async {
    if (_id == null) return;
    try {
      final res = await api.post('conversations/$_id/pet/invite');
      _applyPet(res.map['pet']);
      // Prefetch GLB/Lottie en disco para cuando acepten y se vea el huevo.
      unawaited(PetAssets.ensureLatest());
      if (mounted) toast(context, tr('Enviaste la invitación para criar una mascota.'));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  void _attachMenu() {
    final state = context.read<AppState>();
    actionSheet(context, [
      SheetAction(tr('Cámara'), CupertinoIcons.camera, () => _pickPhoto(ImageSource.camera)),
      SheetAction(tr('Foto de la galería'), CupertinoIcons.photo, () => _pickPhoto(ImageSource.gallery)),
      SheetAction(tr('Grabar video'), CupertinoIcons.videocam, () => _pickVideo(ImageSource.camera)),
      SheetAction(tr('Video de la galería'), CupertinoIcons.film, () => _pickVideo(ImageSource.gallery)),
      if (state.feature('gifs')) SheetAction(tr('GIF y stickers'), CupertinoIcons.smiley, _pickGif),
      SheetAction(tr('Encuesta'), CupertinoIcons.chart_bar_square, _composePoll),
      if (!_isGroup && _user != null) SheetAction(tr('Regalo'), CupertinoIcons.gift, _sendGift),
      SheetAction(tr('Ubicación actual'), CupertinoIcons.location, _sendLocation),
    ]);
  }

  Future<void> _composePoll() async {
    final question = TextEditingController();
    final options = [TextEditingController(), TextEditingController()];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setLocal) {
          return AlertDialog(
            backgroundColor: Tx.surface1,
            title: Text(tr('Nueva encuesta'), style: Tx.body(18, weight: FontWeight.w700)),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                  controller: question,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: fieldDecoration(tr('Pregunta')).copyWith(counterText: ''),
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < options.length; i++) ...[
                  TextField(
                    controller: options[i],
                    maxLength: 40,
                    decoration: fieldDecoration(tr('Opción {n}', {'n': i + 1})).copyWith(counterText: ''),
                  ),
                  const SizedBox(height: 8),
                ],
                if (options.length < 6)
                  TextButton(
                    onPressed: () => setLocal(() => options.add(TextEditingController())),
                    child: Text(tr('Añadir opción'), style: Tx.body(14, weight: FontWeight.w600, color: Tx.accent)),
                  ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancelar'))),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Enviar'), style: TextStyle(color: Tx.accent, fontWeight: FontWeight.w700))),
            ],
          );
        });
      },
    );
    final q = question.text.trim();
    final opts = options.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
    question.dispose();
    for (final c in options) {
      c.dispose();
    }
    if (ok != true || !mounted) return;
    if (q.isEmpty || opts.length < 2) {
      toast(context, tr('Escribe una pregunta y al menos dos opciones.'), error: true);
      return;
    }
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final id = _id;
      final path = id == null ? 'messages' : 'conversations/$id/messages';
      final fields = <String, dynamic>{
        'body': '',
        'poll': {'question': q, 'options': opts},
        if (id == null && _user != null) 'to': _user!.username,
      };
      final res = await api.post(path, fields);
      if (!mounted) return;
      final data = res.map;
      final cid = asInt(data['conversation_id'], id ?? 0);
      if (_id == null && cid > 0) {
        _id = cid;
        AndroidPush.activeChat(cid);
      }
      final msg = data['message'] is Map ? Message.fromJson(asMap(data['message'])) : null;
      if (msg != null) {
        setState(() {
          _messages.removeWhere((m) => m.id == msg.id);
          _messages.add(msg);
          _messages.sort((a, b) => a.id.compareTo(b.id));
        });
      } else {
        await _pollOnce();
      }
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _votePoll(Message m, int option) async {
    try {
      final res = await api.post('messages/${m.id}/poll', {'option': option});
      if (!mounted) return;
      final updated = Message.fromJson(res.map);
      setState(() {
        final i = _messages.indexWhere((x) => x.id == m.id);
        if (i >= 0) _messages[i].poll = updated.poll;
      });
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  /// Regalo en el chat privado: queda como mensaje (lo agrega el servidor) y se paga con el monedero.
  Future<void> _sendGift() async {
    final user = _user;
    if (user == null) return;
    final res = await sendGift(context, user, where: 'message');
    if (res == null || !mounted) return;
    final conversationId = asInt(res['conversation_id']);
    if (_id == null && conversationId > 0) {
      _id = conversationId;
      AndroidPush.activeChat(conversationId);
      _load();
    } else {
      _pollOnce();
    }
  }

  Future<void> _sendLocation() async {
    if (_sending || _locating) return;
    setState(() => _locating = true);
    try {
      final p = await DeviceAccess.exactPosition();
      if (!mounted) return;
      final ok = await confirm(
        context,
        tr('Enviar ubicación'),
        '${p.name ?? tr('Tu ubicación actual')}\n${p.lat.toStringAsFixed(5)}, ${p.lng.toStringAsFixed(5)}\n\n'
            '${_isGroup ? tr('El grupo verá tu ubicación exacta.') : tr('{name} verá tu ubicación exacta.', {'name': _partnerName})}',
        action: tr('Enviar'),
      );
      if (ok) {
        await _deliver(Outgoing(location: {'lat': p.lat, 'lng': p.lng, if (p.name != null) 'name': p.name}, replyTo: _replyTo?.id));
      }
    } on DeviceException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _locating = false);
  }

  // ---------- Notas de voz ----------

  int get _voiceMax => context.read<AppState>().limit('voice_max_seconds', 120);
  int get _voiceMin => context.read<AppState>().limit('voice_min_seconds', 1);

  Future<void> _startRecording() async {
    if (_recording || _sending) return;
    await songPlayer.stop();
    if (!await DeviceAccess.request(Access.microphone)) {
      if (mounted) toast(context, tr('Permite el micrófono en Ajustes › TREVIX para grabar notas de voz.'), error: true);
      return;
    }
    try {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/voz_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 44100, numChannels: 1),
        path: path,
      );
    } catch (_) {
      if (mounted) toast(context, tr('No se pudo iniciar la grabación.'), error: true);
      return;
    }
    _deleteVoiceFile();
    HapticFeedback.mediumImpact();
    setState(() {
      _recording = true;
      _recordStart = DateTime.now();
      _recordSeconds = 0;
      _voicePath = null;
      _gif = null;
    });
    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final start = _recordStart;
      if (!mounted || start == null) return;
      final seconds = DateTime.now().difference(start).inSeconds;
      if (seconds != _recordSeconds) setState(() => _recordSeconds = seconds);
      if (seconds >= _voiceMax) _stopRecording();
    });
  }

  Future<void> _stopRecording() async {
    if (!_recording) return;
    _recordTimer?.cancel();
    final start = _recordStart ?? DateTime.now();
    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {}
    final seconds = DateTime.now().difference(start).inMilliseconds / 1000;
    await songPlayer.restoreSession();
    if (!mounted) return;
    setState(() => _recording = false);
    if (path == null || seconds < _voiceMin) {
      if (path != null) _deleteFile(path);
      toast(context, tr('La nota de voz debe durar al menos {n} s. Mantén la grabación un poco más.', {'n': _voiceMin}), error: true);
      return;
    }
    setState(() {
      _voicePath = path;
      _voiceSeconds = seconds.round().clamp(1, _voiceMax);
    });
  }

  Future<void> _cancelVoice() async {
    _recordTimer?.cancel();
    if (_recording) {
      try {
        await _recorder.cancel();
      } catch (_) {}
      await songPlayer.restoreSession();
    }
    await songPlayer.stop('voice-draft');
    _deleteVoiceFile();
    if (mounted) {
      setState(() {
        _recording = false;
        _voicePath = null;
        _voiceOnce = false;
      });
    }
  }

  void _deleteVoiceFile() {
    final path = _voicePath;
    if (path != null) _deleteFile(path);
  }

  void _deleteFile(String path) {
    final file = File(path);
    file.exists().then((exists) {
      if (exists) file.delete();
    }).catchError((_) {});
  }

  // ---------- Enviar ----------

  Future<void> _send() async {
    final text = _input.text.trim();
    final gif = _gif;
    final voice = _voicePath;
    if (_recording) return;
    if (gif == null && voice == null && text.isNotEmpty && (_id != null || (_user?.username ?? '').isNotEmpty)) {
      _input.clear();
      _sendOptimistic(text);
      return;
    }
    if ((text.isEmpty && gif == null && voice == null) || _sending) return;
    if (voice != null) await songPlayer.stop('voice-draft');
    final ok = await _deliver(Outgoing(
      text: voice != null ? '' : text,
      gif: gif,
      voicePath: voice,
      voiceSeconds: _voiceSeconds,
      voiceOnce: voice != null && _voiceOnce,
      replyTo: _replyTo?.id,
    ));
    if (!ok || !mounted) return;
    if (voice == null) _input.clear();
    if (voice != null) _deleteFile(voice);
    setState(() {
      _gif = null;
      _voicePath = null;
      _voiceOnce = false;
    });
  }

  Future<void> _quickLike() async {
    if (_id != null) return _sendOptimistic('👍');
    await _deliver(Outgoing(text: '👍', replyTo: _replyTo?.id));
  }

  // ---------- Envío optimista de texto ----------

  /// El texto aparece al instante en el chat y se envía en orden en segundo plano, sin bloquear el teclado.
  void _sendOptimistic(String text) {
    final reply = _replyTo;
    final m = Message(
      id: --_pendingSeq,
      conversationId: _id ?? 0,
      senderId: _myId,
      isMine: true,
      body: text,
      createdAt: DateTime.now(),
      reply: reply == null
          ? null
          : MessageReply(id: reply.id, senderId: reply.senderId, senderName: _nameOf(reply), isMine: reply.isMine, text: reply.summary),
    )..pending = true;
    setState(() {
      _replyTo = null;
      _pending.add(m);
      _bubbleEntrance.add(m.id);
    });
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    _enqueue(m, Outgoing(text: text, replyTo: reply?.id));
  }

  void _enqueue(Message m, Outgoing out) {
    _sendQueue = _sendQueue.then((_) => _deliverPending(m, out)).catchError((_) {});
  }

  Future<void> _deliverPending(Message m, Outgoing out) async {
    if (!mounted || !_pending.contains(m)) return;
    try {
      final sent = await ChatSender.send(
        conversationId: _id,
        to: _id == null ? _user?.username : null,
        chatEncrypted: _conversation?.e2ee ?? false,
        myId: _myId,
        out: out,
      );
      final message = sent.message;
      if (!mounted) return;
      setState(() {
        _pending.remove(m);
        if (message != null && !_messages.any((x) => x.id == message.id)) {
          _messages.add(message);
          _bubbleEntrance.add(message.id);
        }
      });
      if (message != null) _decrypt([message]);
      if (_id == null && sent.conversationId > 0) {
        _id = sent.conversationId;
        AndroidPush.activeChat(sent.conversationId);
        _startPolling();
        unawaited(_reloadConversation());
      }
      if (_isIxChat) _triggerIxThinking();
      unawaited(_pollOnce());
    } on E2eeLocked {
      if (!mounted) return;
      setState(() => (m.pending = false, m.failed = true));
      if (await ensureE2ee(context) && mounted) _retryPending(m, out);
    } catch (e) {
      if (!mounted) return;
      setState(() => (m.pending = false, m.failed = true));
      if (e is ApiException && e.status != 0) toastError(context, e);
    }
  }

  void _retryPending(Message m, Outgoing out) {
    setState(() => (m.pending = true, m.failed = false));
    _enqueue(m, out);
  }

  Future<void> _pendingMenu(Message m) async {
    final out = Outgoing(text: m.body ?? '', replyTo: m.reply?.id);
    await actionSheet(context, [
      SheetAction(tr('Reintentar'), CupertinoIcons.arrow_clockwise, () => _retryPending(m, out)),
      SheetAction(tr('Copiar'), CupertinoIcons.doc_on_doc, () => Clipboard.setData(ClipboardData(text: m.body ?? ''))),
      SheetAction(tr('Descartar'), CupertinoIcons.trash, () => setState(() => _pending.remove(m)), destructive: true),
    ]);
  }

  /// Separador de fecha estilo iOS: pastilla clara sobre fondos con wallpaper en modo claro.
  Widget _chatDateChip(DateTime? at, bool onWallpaper) {
    final label = chatDateDivider(at);
    if (onWallpaper && !Tx.isDark) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(210),
          borderRadius: BorderRadius.circular(11),
          boxShadow: [BoxShadow(color: Colors.black.withAlpha(28), blurRadius: 6, offset: const Offset(0, 1))],
        ),
        child: Text(label, style: Tx.body(11.5, weight: FontWeight.w600, color: const Color(0xFF3C3C43))),
      );
    }
    if (onWallpaper) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: Colors.black.withAlpha(70), borderRadius: BorderRadius.circular(10)),
        child: Text(label, style: Tx.body(11.5, weight: FontWeight.w600, color: Colors.white)),
      );
    }
    return Text(label, style: Tx.body(11.5, weight: FontWeight.w600, color: Tx.subtle));
  }

  Widget _pendingRow(Message m, ChatPalette palette, bool onWallpaper) {
    final color = m.failed
        ? Tx.danger
        : (onWallpaper ? (Tx.isDark ? Colors.white70 : const Color(0xFFE9EDEF)) : Tx.subtle);
    return Column(children: [
      Opacity(
        opacity: m.failed ? 1 : .94,
        child: ChatBubble(
          message: m,
          palette: palette,
          first: true,
          last: true,
          avatarSlot: true,
          showAvatar: false,
          isIx: _isIxChat,
          replyName: (r) => r.isMine ? tr('Tú') : r.senderName,
          onLongPress: () {
            if (m.failed) _pendingMenu(m);
          },
        ),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: GestureDetector(
          onTap: m.failed ? () => _retryPending(m, Outgoing(text: m.body ?? '', replyTo: m.reply?.id)) : null,
          child: Padding(
            padding: const EdgeInsets.only(top: 3, right: 4, bottom: 2),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(m.failed ? CupertinoIcons.exclamationmark_circle : CupertinoIcons.clock, size: 13, color: color),
              const SizedBox(width: 3),
              Text(m.failed ? tr('No se envió · Toca para reintentar') : tr('Enviando…'), style: Tx.body(11, color: color)),
            ]),
          ),
        ),
      ),
    ]);
  }

  /// Envía el mensaje (cifrado si el chat lo permite) y lo añade al chat. Devuelve false si falló.
  Future<bool> _deliver(Outgoing out, {bool retried = false}) async {
    if (_sending && !retried) return false;
    setState(() => _sending = true);
    var ok = false;
    try {
      final sent = await ChatSender.send(
        conversationId: _id,
        to: _id == null ? _user?.username : null,
        chatEncrypted: _conversation?.e2ee ?? false,
        myId: _myId,
        out: out,
      );
      final message = sent.message;
      ok = true;
      if (mounted) {
        setState(() {
          _replyTo = null;
          if (message != null && !_messages.any((m) => m.id == message.id)) _messages.add(message);
        });
        if (message != null) _decrypt([message]);
      }
      if (_id == null && sent.conversationId > 0) {
        _id = sent.conversationId;
        AndroidPush.activeChat(sent.conversationId);
        _startPolling();
        _reloadConversation();
      }
      if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      if (_id != null) unawaited(_pollOnce());
    } on E2eeLocked {
      if (mounted) setState(() => _sending = false);
      if (!retried && mounted && await ensureE2ee(context)) return _deliver(out, retried: true);
      return false;
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _sending = false);
    return ok;
  }

  // ---------- Acciones sobre un mensaje ----------

  bool _forwardable(Message m) {
    if (m.deleted || m.viewOnce != null || m.isSystem) return false;
    if (m.encrypted) return m.payload != null && !m.mediaCleared;
    return (m.body ?? '').isNotEmpty || m.imageUrl != null || m.video != null || m.voice != null || m.gif != null || m.location != null;
  }

  bool _canDeleteForAll(Message m) => !m.deleted && (m.isMine || (_isGroup && (_conversation?.group?.isAdmin ?? false)));

  String _nameOf(Message m) => m.isMine ? tr('Tú') : (_isGroup ? (m.sender?.displayName ?? tr('Alguien')) : _partnerName);

  void _reply(Message m) {
    if (m.deleted || !_canWrite || m.isSystem) return;
    setState(() => _replyTo = m);
    _focus.requestFocus();
  }

  bool _canEdit(Message m) {
    if (!m.isMine || m.deleted || m.isSystem || m.encrypted || m.pending) return false;
    if (m.gif != null || m.imageUrl != null || m.voice != null || m.video != null || m.viewOnce != null || m.poll != null) return false;
    if ((m.body ?? '').trim().isEmpty) return false;
    final at = m.createdAt;
    if (at == null) return false;
    return DateTime.now().difference(at) < const Duration(minutes: 15);
  }

  Future<void> _editMessage(Message m) async {
    if (_id == null || !_canEdit(m)) return;
  final controller = TextEditingController(text: m.body ?? '');
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Editar mensaje')),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          maxLength: context.read<AppState>().limit('message_body', 2000),
          decoration: InputDecoration(hintText: tr('Mensaje')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancelar'))),
          TextButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: Text(tr('Guardar'))),
        ],
      ),
    );
    controller.dispose();
    if (next == null || next.isEmpty || next == (m.body ?? '').trim() || !mounted) return;
    try {
      final res = await api.patch('messages/${m.id}', {'body': next});
      final updated = Message.fromJson(res.map);
      if (!mounted) return;
      setState(() {
        final i = _messages.indexWhere((x) => x.id == m.id);
        if (i >= 0) _messages[i] = updated;
      });
      toast(context, tr('Mensaje actualizado.'));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  void _messageMenu(Message m) {
    if (m.isSystem || _id == null) return;
    HapticFeedback.selectionClick();
    final text = m.text;
    final pinLabel = _isGroup ? (m.pinned ? tr('Quitar de destacados') : tr('Destacar')) : (m.pinned ? tr('Dejar de fijar') : tr('Fijar'));
    final actions = <SheetAction>[
      if (!m.deleted && _canWrite) SheetAction(tr('Responder'), CupertinoIcons.reply, () => _reply(m)),
      if (_canEdit(m)) SheetAction(tr('Editar'), CupertinoIcons.pencil, () => _editMessage(m)),
      if (_forwardable(m))
        SheetAction(tr('Reenviar…'), CupertinoIcons.arrowshape_turn_up_right, () => push(context, ForwardScreen(message: m, max: _options.maxForward))),
      if (text.isNotEmpty && m.viewOnce == null)
        SheetAction(tr('Copiar'), CupertinoIcons.doc_on_doc, () {
          Clipboard.setData(ClipboardData(text: text));
          toast(context, tr('Mensaje copiado.'));
        }),
      if (!m.deleted) SheetAction(pinLabel, m.pinned ? CupertinoIcons.pin_slash : CupertinoIcons.pin, () => _pin(m, !m.pinned)),
      if (m.isMine && !m.deleted) SheetAction(tr('Info'), CupertinoIcons.info_circle, () => push(context, MessageInfoScreen(message: m, isGroup: _isGroup))),
      if (!m.deleted) SheetAction(tr('Personalizar reacciones rápidas'), CupertinoIcons.slider_horizontal_3, _editQuickReactions),
      SheetAction(tr('Eliminar para mí'), CupertinoIcons.eye_slash, () => _hide(m)),
      if (_canDeleteForAll(m)) SheetAction(tr('Eliminar para todos'), CupertinoIcons.trash, () => _deleteForAll(m), destructive: true),
      if (!m.isMine && !m.deleted) SheetAction(tr('Reportar mensaje'), CupertinoIcons.flag, () => showReportSheet(context, 'message', m.id), destructive: true),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SheetFrame(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!m.deleted)
              Container(
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(30)),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  for (final e in _options.reactions)
                    ReactionOption(
                      emoji: e,
                      selected: m.myReaction == e,
                      onTap: () {
                        Navigator.pop(ctx);
                        _react(m, e);
                      },
                    ),
                  ReactionOption(
                    icon: CupertinoIcons.add,
                    onTap: () async {
                      Navigator.pop(ctx);
                      final emoji = await pickEmoji(context);
                      if (emoji != null) _react(m, emoji);
                    },
                  ),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Text('${_nameOf(m)}: ${m.summary}',
                  maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: Tx.body(13, color: Tx.subtle)),
            ),
            for (final a in actions)
              InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  a.onTap();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: Row(children: [
                    Icon(a.icon, size: 22, color: a.destructive ? Tx.danger : Tx.text),
                    const SizedBox(width: 14),
                    Expanded(child: Text(a.label, style: Tx.body(16, weight: FontWeight.w500, color: a.destructive ? Tx.danger : Tx.text))),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Future<void> _editQuickReactions() async {
    final options = _options;
    final saved = await editQuickReactions(context, options);
    if (saved != null && mounted) setState(() => options.reactions = saved);
  }

  void _applyReaction(Message m, String? emoji) {
    final counts = <String, int>{for (final r in m.reactions) r.emoji: r.count};
    final mine = m.myReaction;
    if (mine != null) {
      final left = (counts[mine] ?? 1) - 1;
      if (left <= 0) {
        counts.remove(mine);
      } else {
        counts[mine] = left;
      }
    }
    if (emoji != null) counts[emoji] = (counts[emoji] ?? 0) + 1;
    m.reactions = [for (final e in counts.entries) Reaction(e.key, e.value)];
    m.myReaction = emoji;
  }

  Future<void> _react(Message m, String emoji) async {
    if (m.deleted || m.isSystem) return;
    final remove = m.myReaction == emoji;
    final before = (m.reactions, m.myReaction);
    HapticFeedback.lightImpact();
    setState(() => _applyReaction(m, remove ? null : emoji));
    if (!remove && mounted) showReactionBurst(context, emoji);
    try {
      final res = remove ? await api.delete('messages/${m.id}/reaction') : await api.post('messages/${m.id}/reaction', {'emoji': emoji});
      if (mounted) setState(() => m.updateFrom(Message.fromJson(res.map)));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        m.reactions = before.$1;
        m.myReaction = before.$2;
      });
      toastError(context, e);
    }
  }

  Future<void> _pin(Message m, bool pin) async {
    try {
      final res = pin ? await api.post('messages/${m.id}/pin') : await api.delete('messages/${m.id}/pin');
      final pinned = asList(res.map['pinned'], Message.fromJson);
      if (!mounted) return;
      setState(() {
        _conversation?.pinned = pinned;
        _pinIndex = 0;
        final ids = pinned.map((p) => p.id).toSet();
        for (final x in _messages) {
          x.pinned = ids.contains(x.id);
        }
      });
      _decrypt(pinned);
      toast(context, '${res.map['message'] ?? (pin ? tr('Mensaje fijado.') : tr('Mensaje desfijado.'))}');
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _hide(Message m) async {
    if (!await confirm(
        context,
        tr('Eliminar para mí'),
        _isGroup
            ? tr('El mensaje dejará de verse en tu chat. Los demás lo seguirán viendo.')
            : tr('El mensaje dejará de verse en tu chat. {name} lo seguirá viendo.', {'name': _partnerName}),
        action: tr('Eliminar'),
        destructive: true)) {
      return;
    }
    try {
      await api.post('messages/${m.id}/hide');
      if (!mounted) return;
      setState(() {
        _messages.removeWhere((x) => x.id == m.id);
        _conversation?.pinned = [...?_conversation?.pinned.where((p) => p.id != m.id)];
        if (_replyTo?.id == m.id) _replyTo = null;
      });
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _deleteForAll(Message m) async {
    final other = !m.isMine;
    if (!await confirm(
      context,
      tr('Eliminar para todos'),
      other
          ? tr('Como administrador, eliminarás este mensaje de {name} para todo el grupo.', {'name': m.sender?.displayName ?? tr('esta persona')})
          : tr('Se mostrará como «Mensaje eliminado» para todos.'),
      action: tr('Eliminar'),
      destructive: true,
    )) {
      return;
    }
    try {
      await api.delete('messages/${m.id}');
      if (!mounted) return;
      setState(() {
        m.markDeleted();
        _conversation?.pinned = [...?_conversation?.pinned.where((p) => p.id != m.id)];
      });
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  Future<void> _openViewOnce(Message m) async {
    if (m.fileIsAudio) {
      final opened = await playVoiceOnce(context, m);
      if (!opened || !mounted) return;
    } else {
      await pushFade<bool>(context, ViewOnceViewer(message: m));
    }
    if (!mounted) return;
    setState(() {
      m.viewOnce?.viewed = true;
      m.viewOnce?.views = (m.viewOnce?.views ?? 0) + 1;
    });
  }

  Future<void> _openLocation(MessageLocation loc) async {
    final label = Uri.encodeComponent(loc.name ?? tr('Ubicación'));
    final ll = '${loc.lat},${loc.lng}';
    final uris = Platform.isIOS
        ? [Uri.parse('https://maps.apple.com/?ll=$ll&q=$label')]
        : [Uri.parse('geo:$ll?q=$ll($label)'), Uri.parse('https://www.google.com/maps/search/?api=1&query=$ll')];
    for (final uri in uris) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      } catch (_) {}
    }
    if (mounted) toast(context, tr('No se pudo abrir la aplicación de mapas.'), error: true);
  }

  // ---------- Información del chat ----------

  Future<void> _openInfo() async {
    final c = _conversation;
    if (c == null) return;
    final result = await push<ChatInfoResult>(context, ChatInfoScreen(conversation: c));
    if (!mounted) return;
    if (result?.left == true) {
      Navigator.of(context).pop();
      return;
    }
    if (result?.cleared == true) {
      setState(() {
        _messages.clear();
        _older = null;
      });
      await _load();
      return;
    }
    if (result?.search == true) {
      _openSearch();
    } else if (result?.jumpTo != null) {
      _jumpTo(result!.jumpTo!);
    }
    await _reloadConversation();
    _pollOnce();
  }

  Future<void> _openSearch() async {
    final id = _id;
    if (id == null) return;
    final messageId = await push<int>(context, ChatSearchScreen(conversationId: id, partnerName: _partnerName));
    if (messageId != null && mounted) _jumpTo(messageId);
  }

  Future<void> _unblock() async {
    final c = _conversation;
    if (c == null) return;
    try {
      final res = await api.delete('users/${c.user.id}/block');
      if (mounted) toast(context, '${res.map['message'] ?? tr('Desbloqueaste la cuenta.')}');
      await _reloadConversation();
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  void _pinnedList() {
    final pinned = _conversation?.pinned ?? const <Message>[];
    if (pinned.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SheetFrame(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_isGroup ? tr('Mensajes destacados') : tr('Mensajes fijados'), style: Tx.display(17), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          for (final p in pinned)
            ListTile(
              leading: Icon(CupertinoIcons.pin_fill, color: _palette.accent, size: 18),
              title: Text(p.summary, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(15)),
              subtitle: Text(_nameOf(p), style: Tx.body(12, color: Tx.subtle)),
              onTap: () {
                Navigator.pop(ctx);
                _jumpTo(p.id);
              },
              trailing: IconButton(
                tooltip: tr('Quitar'),
                icon: Icon(CupertinoIcons.pin_slash, color: Tx.muted, size: 20),
                onPressed: () {
                  Navigator.pop(ctx);
                  _pin(p, false);
                },
              ),
            ),
        ]),
      ),
    );
  }

  // ---------- Interfaz ----------

  /// «escribiendo…» en los chats privados; en los grupos, quién escribe.
  String? _typingText() {
    final names = _othersTyping;
    if (names.isEmpty) return null;
    if (!_isGroup) return tr('escribiendo…');
    if (names.length == 1) return tr('{name} está escribiendo…', {'name': names.first});
    if (names.length == 2) return tr('{name1} y {name2} están escribiendo…', {'name1': names[0], 'name2': names[1]});
    return tr('Varias personas están escribiendo…');
  }

  String _subtitle() {
    final c = _conversation;
    if (c == null) return '';
    final typing = _typingText();
    if (typing != null) return typing;
    if (c.isGroup) {
      final n = c.group?.membersCount ?? 0;
      return plural(n, 'miembro', 'miembros');
    }
    final seePresence = context.read<AppState>().me?.setting('show_activity') ?? true;
    if (seePresence && _online) return tr('Activo ahora');
    return '@${c.user.username}';
  }

  /// Mensajes propios que la otra persona aún no ha leído.
  int get _unreadSent {
    if (_isGroup || _seenId < 0) return 0;
    return _messages.where((m) => m.isMine && !m.isSystem && !m.deleted && m.id > _seenId).length;
  }

  Widget _unreadSentBanner() {
    final n = _unreadSent;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(color: Tx.surface2, border: Border(bottom: BorderSide(color: Tx.border))),
        child: Row(children: [
          Icon(CupertinoIcons.checkmark_alt_circle, size: 14, color: _palette.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              n == 1 ? tr('1 mensaje enviado sin leer') : tr('{n} mensajes enviados sin leer', {'n': n}),
              style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.muted),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _conversation;
    final blocked = c?.blockedReason;
    final isIx = _isIxChat;
    final accent = isIx ? Tx.accent : _palette.accent;
    final canSeeActivity = context.select<AppState, bool>((s) => s.me?.setting('show_activity') ?? true);
    final resolvedWallpaper = ChatWallpaper.resolve(c?.wallpaper);
    final ixThinking = isIx && (_ixAwaitingReply || _othersTyping.isNotEmpty);
    return Scaffold(
      appBar: GlassBar(
        titleWidget: c == null && _user == null
            ? const SizedBox.shrink()
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: c != null ? _openInfo : null,
                child: Row(children: [
                  if (isIx)
                    Stack(clipBehavior: Clip.none, children: [
                      const IxLogo(size: 38, circular: true, glow: true),
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: Tx.success,
                            shape: BoxShape.circle,
                            border: Border.all(color: Tx.bg, width: 2),
                          ),
                        ),
                      ),
                    ])
                  else if (c != null)
                    ChatAvatar(
                      conversation: c,
                      size: 38,
                      online: canSeeActivity && _online && !c.isGroup,
                    )
                  else if (_user != null)
                    Avatar(user: _user!, size: 38),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Row(children: [
                        Flexible(
                          child: isIx
                              ? GradientText(
                                  _partnerName.isEmpty ? 'IX' : _partnerName,
                                  style: Tx.display(17, weight: FontWeight.w700),
                                )
                              : Text(_partnerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(16, weight: FontWeight.w700)),
                        ),
                        if (!(c?.isGroup ?? true) && (_user?.isVerified ?? false)) ...[const SizedBox(width: 4), const VerifiedBadge(size: 14)],
                        if (isIx) ...[const SizedBox(width: 5), const IxBadge(compact: true)],
                        if (!isIx && _pet?.showPet == true) ...[
                          const SizedBox(width: 6),
                          PetStreakChip(
                            days: _pet!.streakDays,
                            compact: true,
                            lit: _pet!.streakOn || !_pet!.hatched,
                            showDays: _pet!.hatched,
                            onTap: _openPetPanel,
                          ),
                        ],
                      ]),
                      Row(children: [
                        if (!isIx && (c?.e2ee ?? false)) ...[Icon(CupertinoIcons.lock_fill, size: 10, color: Tx.subtle), const SizedBox(width: 3)],
                        if ((c?.disappearSeconds ?? 0) > 0) ...[Icon(CupertinoIcons.timer, size: 11, color: accent), const SizedBox(width: 3)],
                        if (isIx) ...[
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.only(right: 5),
                            decoration: BoxDecoration(
                              color: ixThinking ? Tx.accent : Tx.success,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                        Flexible(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: Text(
                              isIx ? (ixThinking ? tr('IX está pensando…') : tr('Asistente IA oficial · 24/7')) : _subtitle(),
                              key: ValueKey(isIx ? ixThinking : _othersTyping.isNotEmpty),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Tx.body(
                                12,
                                weight: (isIx ? ixThinking : _othersTyping.isNotEmpty) ? FontWeight.w600 : FontWeight.w400,
                                color: isIx
                                    ? (ixThinking ? Tx.accent : Tx.muted)
                                    : (_othersTyping.isNotEmpty ? accent : (_online && !_isGroup ? Tx.success : Tx.subtle)),
                              ),
                            ),
                          ),
                        ),
                      ]),
                    ]),
                  ),
                ]),
              ),
        actions: [
          if (!isIx && c != null && !c.isGroup) ...[
            if (LiveKitConfig.of(context)?.audioCalls ?? false)
              IconButton(
                onPressed: () => startAudioCallToUser(context, _user!),
                tooltip: tr('Llamada de audio'),
                icon: Icon(CupertinoIcons.phone_fill, color: accent, size: 22),
              ),
          ],
          if (c != null)
            IconButton(
              onPressed: _openInfo,
              tooltip: tr('Información del chat'),
              icon: Icon(CupertinoIcons.info_circle_fill, color: accent, size: 26),
            ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Column(children: [
            if ((c?.pinned ?? const []).isNotEmpty) _pinnedBanner(c!.pinned),
            if (_locked) _lockedBanner(),
            if (!isIx && _unreadSent > 0) _unreadSentBanner(),
            if (!isIx && _pet != null && _pet!.isInvite) PetInviteCard(pet: _pet!, onAccept: _acceptPet, onDecline: _declinePet),
            Expanded(
              child: isIx && resolvedWallpaper == 'none'
                  ? _IxBackdrop(child: _body())
                  : ChatWallpaper(name: resolvedWallpaper, child: _body()),
            ),
            if (blocked != null)
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(20, 14, 20, 14 + MediaQuery.of(context).padding.bottom),
                decoration: BoxDecoration(color: Tx.surface1, border: Border(top: BorderSide(color: Tx.border))),
                child: Row(children: [
                  Icon(CupertinoIcons.lock_fill, size: 16, color: Tx.subtle),
                  const SizedBox(width: 10),
                  Expanded(child: Text(blocked, style: Tx.body(13.5, color: Tx.muted))),
                  if (c?.blockedByMe ?? false)
                    TextButton(onPressed: _unblock, child: Text(tr('Desbloquear'), style: Tx.body(14, weight: FontWeight.w600, color: Tx.accent))),
                ]),
              )
            else ...[
              if (isIx && !_typing && !_recording && _voicePath == null && _messages.isNotEmpty)
                _IxQuickPrompts(onSelect: _sendIxPrompt),
              if (!isIx && _pet != null && _pet!.showPet && _pet!.attentionTips.isNotEmpty && !_petTipsDismissed)
                PetAttentionTipsBar(
                  tips: _pet!.attentionTips,
                  highlight: _pet!.needsAttentionToday,
                  onOpen: _openPetPanel,
                  onDismiss: () {
                    setState(() => _petTipsDismissed = true);
                    unawaited(SharedPreferences.getInstance().then((p) => p.setBool(_petTipsDismissedKey, true)));
                  },
                ),
              _composer(busyWallpaper: ChatWallpaper.usesLightForeground(resolvedWallpaper)),
            ],
          ]),
          if (!isIx && _pet != null && _pet!.showPet)
            PetFloatingBubble(
              key: ValueKey('pet-bubble-${_id ?? 0}-${_pet!.stage}'),
              pet: _pet!,
              onTap: _openPetPanel,
            ),
          if (_petStreakAnim)
            PetStreakCelebration(onDone: () {
              if (mounted) setState(() => _petStreakAnim = false);
            }),
        ],
      ),
    );
  }

  Widget _lockedBanner() {
    return Material(
      color: Tx.surface1,
      child: InkWell(
        onTap: _unlock,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Tx.border))),
          child: Row(children: [
            Icon(CupertinoIcons.lock_shield_fill, color: _palette.accent, size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(tr('Este chat está cifrado. Escribe tu PIN para leer y enviar mensajes.'), style: Tx.body(13.5))),
            Text('PIN', style: Tx.body(14, weight: FontWeight.w700, color: _palette.accent)),
          ]),
        ),
      ),
    );
  }

  Widget _pinnedBanner(List<Message> pinned) {
    final index = _pinIndex % pinned.length;
    final p = pinned[index];
    return Material(
      color: Tx.surface1,
      child: InkWell(
        onTap: () {
          _jumpTo(p.id);
          if (pinned.length > 1) setState(() => _pinIndex = index + 1);
        },
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Tx.border))),
          child: Row(children: [
            Container(width: 3, height: 32, decoration: BoxDecoration(gradient: _palette.gradient, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(
                  '${_isGroup ? tr('Mensaje destacado') : tr('Mensaje fijado')}${pinned.length > 1 ? ' ${tr('{n} de {total}', {'n': index + 1, 'total': pinned.length})}' : ''}',
                  style: Tx.body(12, weight: FontWeight.w700, color: _palette.accent),
                ),
                Text(p.summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13.5, color: Tx.text)),
              ]),
            ),
            IconButton(onPressed: _pinnedList, tooltip: tr('Ver todos'), icon: Icon(CupertinoIcons.pin, color: Tx.muted, size: 20)),
          ]),
        ),
      ),
    );
  }

  /// Quién vio cada mensaje: en los chats privados, la foto de la otra persona bajo el último que leyó; en los
  /// grupos, la de cada participante bajo el último que leyó.
  Map<int, List<User>> _seenMap() {
    final out = <int, List<User>>{};
    final visible = _messages.where((m) => !m.isSystem).toList();
    if (visible.isEmpty) return out;
    final c = _conversation;
    if (c == null) return out;
    if (c.isGroup) {
      final me = _myId;
      for (final r in c.readStates) {
        if (r.userId == me || r.lastReadId <= 0) continue;
        final target = visible.lastWhere((m) => m.id <= r.lastReadId, orElse: () => Message(id: 0, conversationId: 0));
        if (target.id > 0) out.putIfAbsent(target.id, () => []).add(r.user);
      }
    } else if (_seenId > 0) {
      final target = visible.lastWhere((m) => m.isMine && m.id <= _seenId, orElse: () => Message(id: 0, conversationId: 0));
      if (target.id > 0) out[target.id] = [c.user];
    }
    return out;
  }

  bool _sameCluster(Message a, Message b) =>
      !a.isSystem &&
      !b.isSystem &&
      a.senderId == b.senderId &&
      a.createdAt != null &&
      b.createdAt != null &&
      b.createdAt!.difference(a.createdAt!).inMinutes.abs() < 5;

  Widget _body() {
    if (_loading) return const Loading();
    if (_error != null) {
      return ErrorState(
          error: _error!,
          onRetry: () {
            setState(() {
              _loading = true;
              _error = null;
            });
            _load();
          });
    }
    if (_messages.isEmpty && _pending.isEmpty && _othersTyping.isEmpty && !_ixAwaitingReply) {
      if (_isIxChat) {
        return _IxHeroEmpty(name: _partnerName.isEmpty ? 'IX' : _partnerName, onPrompt: _sendIxPrompt);
      }
      final c = _conversation;
      final user = _user;
      return Center(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (c != null) ChatAvatar(conversation: c, size: 90) else if (user != null) Avatar(user: user, size: 90),
            const SizedBox(height: 14),
            Text(_partnerName, style: Tx.display(20)),
            const SizedBox(height: 6),
            Text(_isGroup ? tr('Escribe el primer mensaje del grupo.') : tr('Saluda y empieza la conversación.'), style: Tx.body(14, color: Tx.muted)),
            if (e2ee.ready) ...[
              const SizedBox(height: 14),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(CupertinoIcons.lock_fill, size: 12, color: Tx.subtle),
                const SizedBox(width: 5),
                Text(tr('Cifrado de extremo a extremo cuando todos usan la app'), style: Tx.body(12, color: Tx.subtle)),
              ]),
            ],
          ]),
        ),
      );
    }
    final isIx = _isIxChat;
    final showThinking = _othersTyping.isNotEmpty || (isIx && _ixAwaitingReply);
    final lastMine = _messages.lastWhere((m) => m.isMine && !m.isSystem, orElse: () => Message(id: 0, conversationId: 0)).id;
    final onWallpaper = ChatWallpaper.usesLightForeground(ChatWallpaper.resolve(_conversation?.wallpaper));
    final seen = _seenMap();
    final palette = _palette;
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: ListView.builder(
        controller: _scroll,
        reverse: true,
        addAutomaticKeepAlives: false,
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        itemCount: _messages.length + _pending.length + (_older != null ? 1 : 0) + (showThinking ? 1 : 0),
        itemBuilder: (context, row) {
          if (showThinking && row == 0) {
            return isIx ? const _IxThinkingBubble() : _TypingBubble(label: _isGroup ? _typingText() : null);
          }
          var i = showThinking ? row - 1 : row;
          if (i < _pending.length) return _pendingRow(_pending[_pending.length - 1 - i], palette, onWallpaper);
          i -= _pending.length;
          if (i >= _messages.length) return const Loading(padding: 16);
          final index = _messages.length - 1 - i;
          final m = _messages[index];
          final prev = index > 0 ? _messages[index - 1] : null;
          final next = index < _messages.length - 1 ? _messages[index + 1] : null;
          final showDate = prev == null || m.createdAt == null || prev.createdAt == null || m.createdAt!.difference(prev.createdAt!).inMinutes > 30;
          final nextDate = next != null && next.createdAt != null && m.createdAt != null && next.createdAt!.difference(m.createdAt!).inMinutes > 30;
          final first = showDate || !_sameCluster(prev, m);
          final last = next == null || nextDate || !_sameCluster(m, next);
          final metaOnWallpaper = onWallpaper
              ? (Tx.isDark ? Colors.white.withAlpha(215) : const Color(0xFFE9EDEF))
              : Tx.subtle;
          final seenBy = seen[m.id];
          return KeyedSubtree(
            key: _keyFor(m.id),
            child: RepaintBoundary(
              child: Column(children: [
                if (showDate)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: _chatDateChip(m.createdAt, onWallpaper),
                  ),
                if (m.isSystem)
                  SystemNote(text: m.systemText ?? '', onWallpaper: onWallpaper, code: m.systemCode)
                else
                  SwipeToReply(
                    enabled: !m.deleted && _canWrite,
                    onReply: () => _reply(m),
                    child: ChatBubbleEntrance(
                      animate: _bubbleEntrance.remove(m.id),
                      mine: m.isMine,
                      child: ChatBubble(
                        message: m,
                        palette: palette,
                        first: first,
                        last: last,
                        showTime: last,
                        onWallpaper: onWallpaper,
                        timeColor: metaOnWallpaper,
                        highlight: _highlight == m.id,
                        showName: _isGroup && first,
                        avatarSlot: true,
                        showAvatar: last && (isIx || m.sender != null || !_isGroup),
                        isIx: isIx,
                        replyName: (r) => r.isMine ? tr('Tú') : (_isGroup ? r.senderName : _partnerName),
                        onAvatarTap: m.sender != null ? () => openProfile(context, m.sender!.username) : null,
                        onLongPress: () => _messageMenu(m),
                        onDoubleTap: m.deleted || m.viewOnce != null ? null : () => _react(m, _options.reactions.isEmpty ? '🖤' : _options.reactions.first),
                        onReplyTap: m.reply != null && m.reply!.available ? () => _jumpTo(m.reply!.id) : null,
                        onLocationTap: () {
                          final loc = m.location ?? MessageLocation.maybe(m.payload?.location);
                          if (loc != null) _openLocation(loc);
                        },
                        onViewOnce: () => _openViewOnce(m),
                        onUnlock: m.encrypted && !e2ee.ready ? _unlock : null,
                        onPollVote: _canWrite ? _votePoll : null,
                      ),
                    ),
                  ),
                if (!isIx && seenBy != null && seenBy.isNotEmpty)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(padding: const EdgeInsets.only(top: 3, right: 2), child: SeenAvatars(users: seenBy, size: 15)),
                  )
                else if (!isIx && m.id == lastMine && m.isMine && !m.deleted && !_isGroup)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3, right: 2),
                      child: m.id <= _seenId && _user != null
                          ? SeenAvatars(users: [_user!], size: 15)
                          : Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(CupertinoIcons.checkmark_alt, size: 12, color: metaOnWallpaper.withAlpha(200)),
                              const SizedBox(width: 3),
                              Text(tr('Enviado'), style: Tx.body(11, color: metaOnWallpaper)),
                            ]),
                    ),
                  ),
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _composer({required bool busyWallpaper}) {
    final gif = _gif;
    final reply = _replyTo;
    final state = context.read<AppState>();
    final isIx = _isIxChat;
    final accent = isIx ? Tx.accent : _palette.accent;
    final barFill = busyWallpaper
        ? (Tx.isDark ? const Color(0xE80F0F12) : const Color(0xF2FFFFFF))
        : (Tx.isDark ? Tx.surface1 : const Color(0xFFFAFBFC));
    final fieldFill = busyWallpaper
        ? (Tx.isDark ? const Color(0xFF1A1A22) : Colors.white.withAlpha(245))
        : (Tx.isDark ? const Color(0xFF1E1E24) : Tx.surface2);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: barFill,
        border: Border(top: BorderSide(color: (busyWallpaper ? Colors.white : Tx.border).withAlpha(busyWallpaper ? (Tx.isDark ? 28 : 110) : 160))),
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(Tx.isDark ? 48 : (busyWallpaper ? 22 : 16)), blurRadius: 16, offset: const Offset(0, -4))],
      ),
      child: Container(
      color: Colors.transparent,
      padding: EdgeInsets.fromLTRB(8, 8, 8, 8 + (MediaQuery.of(context).viewInsets.bottom > 0 ? 0 : MediaQuery.of(context).padding.bottom)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (reply != null)
          Container(
            margin: const EdgeInsets.fromLTRB(8, 0, 4, 6),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(reply.isMine ? tr('Respondiéndote a ti') : tr('Respondiendo a {name}', {'name': _nameOf(reply)}), style: Tx.body(12.5, weight: FontWeight.w700)),
                  Text(reply.summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13, color: Tx.muted)),
                ]),
              ),
              IconButton(onPressed: () => setState(() => _replyTo = null), icon: Icon(CupertinoIcons.xmark, color: Tx.muted, size: 18)),
            ]),
          ),
        if (_recording)
          _recordingBar()
        else if (_voicePath != null)
          _voiceDraftBar()
        else ...[
          if (gif != null) GifAttachment(gif: gif, onRemove: () => setState(() => _gif = null)),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (isIx) ...[
              _ComposerIcon(icon: CupertinoIcons.photo_fill, color: accent, onTap: () => _pickPhoto(ImageSource.gallery)),
              if (state.feature('voice_notes')) _ComposerIcon(icon: CupertinoIcons.mic_fill, color: accent, onTap: _startRecording),
            ] else if (_typing)
              _ComposerIcon(icon: CupertinoIcons.chevron_right, color: accent, onTap: () => setState(() => _typing = false))
            else ...[
              _ComposerIcon(
                icon: CupertinoIcons.add_circled_solid,
                color: accent,
                busy: _locating,
                onTap: _attachMenu,
              ),
              _ComposerIcon(icon: CupertinoIcons.camera_fill, color: accent, onTap: () => _pickPhoto(ImageSource.camera)),
              _ComposerIcon(icon: CupertinoIcons.photo_fill, color: accent, onTap: () => _pickPhoto(ImageSource.gallery)),
              if (state.feature('voice_notes')) _ComposerIcon(icon: CupertinoIcons.mic_fill, color: accent, onTap: _startRecording),
            ],
            const SizedBox(width: 4),
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                decoration: BoxDecoration(
                  color: fieldFill,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: _focus.hasFocus
                        ? accent.withAlpha(isIx ? 140 : 90)
                        : (isIx
                            ? Tx.alpha(Tx.accent, .22)
                            : (busyWallpaper && !Tx.isDark ? Colors.black.withAlpha(18) : Tx.border.withAlpha(140))),
                  ),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: state.limit('message_body', 2000),
                      textCapitalization: TextCapitalization.sentences,
                      style: Tx.body(15.5),
                      onTap: () => setState(() => _typing = _input.text.trim().isNotEmpty),
                      decoration: InputDecoration(
                        hintText: isIx ? tr('Pregúntale a IX…') : tr('Mensaje'),
                        hintStyle: Tx.body(15.5, color: Tx.subtle),
                        counterText: '',
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
                      ),
                    ),
                  ),
                  if (!isIx)
                    GestureDetector(
                      onTap: _pickEmoji,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 10, 8),
                        child: Icon(CupertinoIcons.smiley_fill, color: accent, size: 24),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(width: 4),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _input,
              builder: (_, value, __) {
                final hasContent = value.text.trim().isNotEmpty || _gif != null;
                if (_sending) {
                  return const SizedBox(width: 44, height: 40, child: Center(child: CupertinoActivityIndicator()));
                }
                if (!hasContent) {
                  if (isIx) {
                    return Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: Tx.surface3, shape: BoxShape.circle, border: Border.all(color: Tx.border)),
                      child: Icon(CupertinoIcons.arrow_up, color: Tx.subtle, size: 20),
                    );
                  }
                  return GestureDetector(
                    onTap: _quickLike,
                    child: const SizedBox(width: 44, height: 40, child: Center(child: Text('👍', style: TextStyle(fontSize: 26)))),
                  );
                }
                return GestureDetector(
                  onTap: _send,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: isIx ? Tx.brand : _palette.gradient,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: (isIx ? Tx.brandColors.core : accent).withAlpha(80), blurRadius: 10, offset: const Offset(0, 3))],
                    ),
                    child: Icon(isIx ? CupertinoIcons.arrow_up : CupertinoIcons.paperplane_fill, color: Colors.white, size: isIx ? 21 : 22),
                  ),
                );
              },
            ),
          ]),
        ],
      ]),
      ),
    );
  }

  Widget _recordingBar() {
    return SizedBox(
      height: 48,
      child: Row(children: [
        IconButton(onPressed: _cancelVoice, tooltip: tr('Descartar nota de voz'), icon: const Icon(CupertinoIcons.trash, color: Tx.danger)),
        const _RecDot(),
        const SizedBox(width: 10),
        Expanded(
          child: Text(tr('Grabando… {time} / {max}', {'time': clock(_recordSeconds), 'max': clock(_voiceMax)}), style: Tx.body(15, weight: FontWeight.w600)),
        ),
        GestureDetector(
          onTap: _stopRecording,
          child: Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(color: Tx.danger, shape: BoxShape.circle),
            child: const Icon(CupertinoIcons.stop_fill, color: Colors.white, size: 19),
          ),
        ),
      ]),
    );
  }

  Widget _voiceDraftBar() {
    final draft = Song(id: 0, title: tr('Nota de voz'), duration: _voiceSeconds, audioUrl: Uri.file(_voicePath!).toString());
    return SizedBox(
      height: 48,
      child: Row(children: [
        IconButton(onPressed: _sending ? null : _cancelVoice, tooltip: tr('Descartar nota de voz'), icon: const Icon(CupertinoIcons.trash, color: Tx.danger)),
        PlayButton(playKey: 'voice-draft', song: draft, size: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            _voiceOnce ? tr('Una sola vez · {time}', {'time': clock(_voiceSeconds)}) : tr('Nota de voz · {time}', {'time': clock(_voiceSeconds)}),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Tx.body(15, weight: FontWeight.w600),
          ),
        ),
        Tooltip(
          message: tr('Escuchar una sola vez'),
          child: GestureDetector(
            onTap: _sending
                ? null
                : () {
                    setState(() => _voiceOnce = !_voiceOnce);
                    if (_voiceOnce) toast(context, tr('Se podrá escuchar una sola vez.'));
                  },
            child: Container(
              width: 34,
              height: 34,
              margin: const EdgeInsets.only(right: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _voiceOnce ? _palette.accent : Colors.transparent,
                border: Border.all(color: _voiceOnce ? _palette.accent : Tx.muted, width: 1.6),
              ),
              child: Text('1', style: Tx.body(14, weight: FontWeight.w800, color: _voiceOnce ? Colors.white : Tx.muted)),
            ),
          ),
        ),
        _sending
            ? const SizedBox(width: 44, height: 44, child: Center(child: CupertinoActivityIndicator()))
            : GestureDetector(
                onTap: _send,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(gradient: _palette.gradient, shape: BoxShape.circle),
                  child: const Icon(CupertinoIcons.paperplane_fill, color: Colors.white, size: 19),
                ),
              ),
      ]),
    );
  }
}

class _ComposerIcon extends StatelessWidget {
  const _ComposerIcon({required this.icon, required this.color, required this.onTap, this.busy = false});

  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 38,
        height: 40,
        child: Center(child: busy ? const CupertinoActivityIndicator() : Icon(icon, color: color, size: 25)),
      ),
    );
  }
}

/// Punto rojo que late mientras se graba.
class _RecDot extends StatefulWidget {
  const _RecDot();

  @override
  State<_RecDot> createState() => _RecDotState();
}

class _RecDotState extends State<_RecDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: .35, end: 1).animate(_c),
      child: Container(width: 12, height: 12, decoration: const BoxDecoration(color: Tx.danger, shape: BoxShape.circle)),
    );
  }
}

/// Burbuja con tres puntos que saltan mientras la otra persona (o alguien del grupo) escribe.
class _TypingBubble extends StatefulWidget {
  const _TypingBubble({this.label});

  /// En los grupos, quién escribe.
  final String? label;

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bubble = Tx.isDark ? const Color(0xFF26262B) : const Color(0xFFEDEDF1);
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 36, top: 6, bottom: 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.label != null)
            Padding(padding: const EdgeInsets.only(left: 12, bottom: 3), child: Text(widget.label!, style: Tx.body(11.5, color: Tx.subtle))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: bubble, borderRadius: BorderRadius.circular(20)),
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  _dot(i),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _dot(int i) {
    final t = (_c.value - i * .16) % 1.0;
    final wave = t < .5 ? math.sin(t * 2 * math.pi) : 0.0;
    return Transform.translate(
      offset: Offset(0, -4 * wave),
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: Tx.alpha(Tx.muted, .55 + .45 * wave), shape: BoxShape.circle),
      ),
    );
  }
}

/// Fondo atmosférico sutil para el chat oficial con IX (sin imágenes pesadas; 60/120 fps).
class _IxBackdrop extends StatelessWidget {
  const _IxBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final b = Tx.brandColors;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: Tx.bg),
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.85),
                radius: 1.15,
                colors: [
                  Tx.alpha(b.core, Tx.isDark ? .18 : .09),
                  Tx.alpha(b.tertiary, Tx.isDark ? .07 : .04),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.45, 1.0],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Pantalla de bienvenida del chat con IX cuando aún no hay mensajes: logo con brillo y accesos rápidos.
class _IxHeroEmpty extends StatelessWidget {
  const _IxHeroEmpty({required this.name, required this.onPrompt});

  final String name;
  final ValueChanged<String> onPrompt;

  @override
  Widget build(BuildContext context) {
    final prompts = <(IconData, String, String)>[
      (CupertinoIcons.checkmark_seal_fill, tr('Verificado'), tr('¿Cómo puedo obtener la insignia de verificado?')),
      (CupertinoIcons.ant_fill, tr('Reportar un error'), tr('Encontré un error en la app y quiero reportarlo')),
      (CupertinoIcons.lock_shield_fill, tr('Privacidad y seguridad'), tr('¿Cómo protejo mi cuenta y mi privacidad?')),
      (CupertinoIcons.lightbulb_fill, tr('Sugerir una mejora'), tr('Tengo una idea para mejorar TREVIX')),
    ];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const IxLogo(size: 76, glow: true, ring: true),
          const SizedBox(height: 18),
          GradientText(tr('Hola, soy {name}', {'name': name}), style: Tx.display(25, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              tr('Tu asistente inteligente de TREVIX. Resuelvo dudas, registro errores y paso tus ideas al equipo.'),
              textAlign: TextAlign.center,
              style: Tx.body(14, color: Tx.muted, height: 1.45),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              _ixCapabilityPill(CupertinoIcons.bolt_fill, tr('Respuestas al instante')),
              _ixCapabilityPill(CupertinoIcons.shield_lefthalf_fill, tr('Soporte oficial')),
            ],
          ),
          const SizedBox(height: 22),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final p in prompts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Material(
                      color: Tx.surface2,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => onPrompt(p.$3),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Tx.border),
                          ),
                          child: Row(children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(gradient: Tx.brandSoft, borderRadius: BorderRadius.circular(10)),
                              child: Icon(p.$1, size: 16, color: Tx.accent),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(p.$2, style: Tx.body(14, weight: FontWeight.w600)),
                                Text(p.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.muted)),
                              ]),
                            ),
                            Icon(CupertinoIcons.arrow_up_right, size: 15, color: Tx.subtle),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _ixCapabilityPill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        gradient: Tx.brandSoft,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Tx.alpha(Tx.accent, .28)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: Tx.accent),
        const SizedBox(width: 5),
        Text(label, style: Tx.body(12, weight: FontWeight.w600, color: Tx.accent)),
      ]),
    );
  }
}

/// Chips rápidos sobre el compositor del chat con IX para consultas frecuentes con un toque.
class _IxQuickPrompts extends StatelessWidget {
  const _IxQuickPrompts({required this.onSelect});

  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, String)>[
      (CupertinoIcons.checkmark_seal_fill, tr('Verificado'), tr('¿Cómo puedo obtener la insignia de verificado?')),
      (CupertinoIcons.ant_fill, tr('Reportar error'), tr('Quiero reportar un error en la app')),
      (CupertinoIcons.lock_shield_fill, tr('Privacidad'), tr('¿Cómo gestiono la privacidad de mi cuenta?')),
      (CupertinoIcons.lightbulb_fill, tr('Sugerencia'), tr('Tengo una sugerencia para TREVIX')),
      (CupertinoIcons.person_2_fill, tr('Equipo humano'), tr('Necesito hablar con una persona del equipo de soporte')),
    ];
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: Tx.surface1,
        border: Border(top: BorderSide(color: Tx.border)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final item = items[i];
          return GestureDetector(
            onTap: () => onSelect(item.$3),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: Tx.surface2,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: Tx.alpha(Tx.accent, .24)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(item.$1, size: 13, color: Tx.accent),
                const SizedBox(width: 6),
                Text(item.$2, style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.text)),
              ]),
            ),
          );
        },
      ),
    );
  }
}

/// Indicador animado «IX está pensando…» con el logo de IX mientras llega la respuesta.
class _IxThinkingBubble extends StatefulWidget {
  const _IxThinkingBubble();

  @override
  State<_IxThinkingBubble> createState() => _IxThinkingBubbleState();
}

class _IxThinkingBubbleState extends State<_IxThinkingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1150))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: IxLogo(size: 28, circular: true, glow: true),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: Tx.isDark ? Tx.surface2 : Tx.surface1,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(6),
              ),
              border: Border.all(color: Tx.alpha(Tx.accent, .32)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AnimatedBuilder(
                animation: _c,
                builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 4.5),
                    _dot(i),
                  ],
                ]),
              ),
              const SizedBox(width: 10),
              Text(tr('IX está pensando…'), style: Tx.body(13, weight: FontWeight.w600, color: Tx.accent)),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _dot(int i) {
    final t = (_c.value - i * .18) % 1.0;
    final wave = t < .5 ? math.sin(t * 2 * math.pi) : 0.0;
    return Transform.translate(
      offset: Offset(0, -3.5 * wave),
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          gradient: Tx.brand,
          shape: BoxShape.circle,
          boxShadow: wave > .4 ? [BoxShadow(color: Tx.alpha(Tx.brandColors.core, .5), blurRadius: 6)] : null,
        ),
      ),
    );
  }
}
