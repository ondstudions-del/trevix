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
import '../../core/chat_media.dart';
import '../../core/chat_outbox.dart';
import '../../core/chat_presence.dart';
import '../../core/chat_sender.dart';
import '../../core/network.dart';
import '../../core/device.dart';
import '../../core/events.dart';
import '../../core/livekit_api.dart';
import '../../core/livekit_nav.dart';
import '../../core/chat_translation.dart';
import '../../core/e2ee.dart';
import '../../core/format.dart';
import '../../core/haptics.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/private_chats.dart';
import '../../core/push.dart';
import '../../core/routes.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/twemoji.dart';
import '../../models/models.dart';
import '../../widgets/chat_reactions_anim.dart';
import '../../widgets/chat_wallpaper.dart';
import 'dart:ui' show ImageFilter;

import '../../core/appearance.dart';
import '../../widgets/chat_glass.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_picker.dart';
import '../../widgets/gift_banner.dart';
import '../../widgets/gif_picker.dart';
import '../../widgets/logo.dart';
import '../../widgets/message_focus_sheet.dart';
import '../../widgets/song_chip.dart';
import '../../widgets/report_sheet.dart';
import '../wallet/gifts_screen.dart';
import '../../widgets/media_gallery.dart';
import 'chat_bubble.dart';
import 'chat_info_screen.dart';
import 'chat_media_library.dart';
import 'chat_search_screen.dart';
import 'chat_style.dart';
import 'chat_video.dart';
import 'chat_video_viewer.dart';
import 'e2ee_screens.dart';
import 'forward_screen.dart';
import 'reactions_sheet.dart';
import 'message_info_screen.dart';
import '../editor/media_editor_screen.dart';
import '../../core/video_tools.dart';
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
import '../../widgets/emoji_text.dart';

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

  /// Mensajes enviados que el servidor aún no confirmó (ids negativos, fuera de [_messages] para no alterar el sondeo).
  final List<Message> _pending = [];
  final Map<int, Outgoing> _pendingOut = {};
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
  int _groupActionId = 0;
  String _since = '';
  Map<String, dynamic>? _rawConversation;

  /// Chat privado abierto desde fuera de los chats privados (aviso, perfil): se pidió el PIN aquí y al salir se bloquea.
  bool _askedPin = false;
  bool _unlockedHere = false;

  final _input = EmojiEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  Gif? _gif;
  Message? _replyTo;
  bool _sending = false;
  bool _locating = false;
  bool _typing = false;
  DateTime? _typingSent;
  String? _presenceSent;
  List<String> _othersTyping = const [];

  /// En los grupos, quienes escriben con su foto (junto a la burbuja de los puntos).
  List<User> _typingUsers = const [];
  List<String> _othersRecording = const [];
  VoidCallback? _chatPulseListener;
  VoidCallback? _netListener;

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

  /// Botón flotante para volver a los últimos mensajes después de subir en la conversación.
  final _showJumpDown = ValueNotifier<bool>(false);

  Future<void> _jumpToLatest() async {
    if (!_scroll.hasClients) return;
    HapticFeedback.selectionClick();
    if (_scroll.offset > 4000) _scroll.jumpTo(1500);
    await _scroll.animateTo(0, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  void _openSecurityCode() {
    final id = _id;
    if (id == null) return;
    push(context, SecurityCodeScreen(conversationId: id, title: _partnerName));
  }
  bool get _isGroup => _conversation?.isGroup ?? false;
  bool _allows(String permission) => _conversation?.allows(permission) ?? true;

  /// La vista previa de enlaces se muestra según el rol de quien envió el mensaje.
  bool _linkPreviewFor(Message m) {
    final g = _conversation?.group;
    if (!_isGroup || g == null || (g.permissions['link_previews'] ?? true)) return true;
    final sender = m.isMine ? _myId : (m.senderId ?? 0);
    return g.roleOf(sender) != 'member';
  }
  bool get _isIxChat => !_isGroup && ((_conversation?.ixChat ?? false) || isIxAccount(_user?.username, supportUsername: context.read<AppState>().supportUsername) || isIxAccount(_conversation?.user.username, supportUsername: context.read<AppState>().supportUsername));
  bool get _canWrite => _conversation?.blockedReason == null;
  ChatPalette get _palette => ChatPalette.of(_conversation?.theme);
  int get _myId => context.read<AppState>().me?.user.id ?? 0;

  void _applyPartnerPresence(Conversation c, {bool? serverOnline, DateTime? lastSeenAt}) {
    if (serverOnline != null) c.lastSeenAt = lastSeenAt;
    final see = context.read<AppState>().me?.setting('show_activity') ?? true;
    if (!see) {
      c.online = false;
      c.lastSeenAt = null;
      _online = false;
      return;
    }
    final flag = serverOnline ?? c.online;
    c.online = ChatPresence.resolveOnline(
      isGroup: c.isGroup,
      available: c.available,
      serverOnline: flag,
    );
    _online = c.online;
  }

  /// El chat tiene mensajes cifrados y este teléfono aún no tiene la clave.
  @override
  void initState() {
    super.initState();
    messagesSurfaceDepth.value++;
    WidgetsBinding.instance.addObserver(this);
    unawaited(SharedPreferences.getInstance().then((p) {
      if (mounted && p.getBool(_petTipsDismissedKey) == true) setState(() => _petTipsDismissed = true);
    }));
    _input.addListener(() {
      final typing = _input.text.trim().isNotEmpty;
      _lastActivity = DateTime.now();
      if (typing != _typing) setState(() => _typing = typing);
      _signalTyping(typing);
    });
    _focus.addListener(() {
      if (mounted) setState(() {});
    });
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      if (_scroll.position.extentAfter < 300) _loadOlder();
      _showJumpDown.value = _scroll.offset > 600;
    });
    _expiry = Timer.periodic(const Duration(seconds: 10), (_) => _dropExpired());
    _chatPulseListener = () {
      if (!mounted || _id == null) return;
      // Cualquier pulso FCM/contadores refresca el chat abierto (sin bloquear UI).
      unawaited(_pollOnce());
    };
    chatPulse.addListener(_chatPulseListener!);
    _netListener = () {
      if (!mounted) return;
      if (NetworkStatus.instance.online) {
        unawaited(_flushOutbox());
        unawaited(_pollOnce());
      }
    };
    NetworkStatus.instance.addListener(_netListener!);
    ChatTranslation.instance.addListener(_onTranslated);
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
      unawaited(_restoreOutboxBubbles());
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    messagesSurfaceDepth.value = (messagesSurfaceDepth.value - 1).clamp(0, 99);
    if (_id != null) AndroidPush.activeChat(0);
    _signalPresence('none');
    if (_chatPulseListener != null) chatPulse.removeListener(_chatPulseListener!);
    if (_netListener != null) NetworkStatus.instance.removeListener(_netListener!);
    ChatTranslation.instance.removeListener(_onTranslated);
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
    _showJumpDown.dispose();
    if (_unlockedHere) privateChats.lock();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _lastActivity = DateTime.now();
      _startPolling();
      _pollOnce();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();
      _signalPresence('none');
      if (_recording) _stopRecording();
      _persistCache();
    }
  }

  /// Chat abierto: poll para typing/grabando/mensajes nuevos (más seguido mientras el otro escribe; los push
  /// de mensaje refrescan al instante vía chatPulse).
  void _startPolling() {
    _poll?.cancel();
    if (_id == null) return;
    final busy = _othersTyping.isNotEmpty || _othersRecording.isNotEmpty || _ixAwaitingReply;
    var tick = 0;
    _poll = Timer.periodic(Duration(milliseconds: busy ? 1500 : 2500), (_) {
      tick++;
      if (!busy) {
        final idle = DateTime.now().difference(_lastActivity).inSeconds;
        // Sin actividad durante un rato se consulta cada 5 s y luego cada 10 s.
        if (idle > 120 ? tick % 4 != 0 : (idle > 40 && tick.isOdd)) return;
      }
      _pollOnce();
    });
  }

  DateTime _lastActivity = DateTime.now();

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

  /// Avisa que escribes (compat) vía presencia tipada.
  void _signalTyping(bool typing) => _signalPresence(typing ? 'typing' : 'none');

  /// Presencia: none | typing | recording (throttle 2–3 s).
  void _signalPresence(String state) {
    final id = _id;
    if (id == null) return;
    final next = (state == 'typing' || state == 'recording') ? state : 'none';
    if (next != 'none' && !_canWrite) return;
    final now = DateTime.now();
    if (next != 'none') {
      if (_presenceSent == next && _typingSent != null && now.difference(_typingSent!) < const Duration(seconds: 2)) {
        return;
      }
      _typingSent = now;
      _presenceSent = next;
    } else {
      if (_presenceSent == null && _typingSent == null) return;
      _typingSent = null;
      _presenceSent = null;
    }
    () async {
      try {
        await api.post('conversations/$id/typing', {'state': next, 'typing': next == 'typing'});
      } catch (_) {}
    }();
  }

  void _onTranslated() {
    if (mounted) setState(() {});
  }

  void _applyCache(ChatCacheEntry cached) {
    setState(() {
      _conversation = cached.conversation;
      final seen = cached.conversation.lastSeenAt;
      if (seen == null || DateTime.now().difference(seen) > const Duration(seconds: 40)) cached.conversation.online = false;
      _applyPartnerPresence(cached.conversation);
      _messages
        ..clear()
        ..addAll(cached.messages);
      _dropHiddenActions();
      _older = cached.older;
      _seenId = cached.seenId;
      _since = cached.since;
      _rawConversation = cached.rawConversation ?? _rawConversation;
      _loading = false;
      _error = null;
    });
    _decrypt([...cached.messages, ...cached.conversation.pinned]);
    unawaited(_hydrateLocalMedia(_messages));
    _startPolling();
  }

  /// Enlaza archivos ya guardados en chat_cache/ para previews offline sin red.
  Future<void> _hydrateLocalMedia(List<Message> list) async {
    final cid = _id;
    if (cid == null || list.isEmpty) return;
    var changed = false;
    var checked = 0;
    for (final m in list.reversed) {
      if (m.localPath != null || m.id <= 0) continue;
      if (m.imageUrl == null && m.video == null && m.voice == null && m.file == null) continue;
      final hit = await ChatMedia.cached(cid, m.id, key: m.mediaKey);
      if (hit != null) {
        m.localPath = hit.path;
        changed = true;
      }
      checked++;
      // Solo los más recientes; cede el event loop para no bloquear frames.
      if (checked >= 24) break;
      await Future<void>.delayed(Duration.zero);
    }
    if (changed && mounted) setState(() {});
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
    final rawConversation = _rawConversation ?? ChatCache.rawConversationOf(id);
    if (rawConversation != null) {
      unawaited(ChatCache.saveFromApi(
        conversationId: id,
        conversation: rawConversation,
        messages: [for (final m in _messages) if (m.raw != null) m.raw!],
        older: _older,
        since: _since,
        seenId: _seenId,
      ));
    }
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
      if (!e2ee.ready && uid > 0) {
        unawaited(e2ee.load(uid).then((_) {
          if (!mounted || !e2ee.ready) return;
          setState(() {});
          _decrypt([..._messages, ...?_conversation?.pinned]);
        }, onError: (_) {}));
      }
      final results = await Future.wait([
        api.get('conversations/$_id'),
        api.get('conversations/$_id/messages', {'read': 1}),
      ]);
      if (!mounted) return;
      final conv = Conversation.fromJson(results[0].map);
      final history = results[1];
      final list = history.list.map(Message.fromJson).where((m) => !m.expired).toList();
      final previous = {for (final m in _messages) m.id: m};
      for (final m in list) {
        final old = previous[m.id];
        if (old == null) continue;
        if (!old.sameContent(m) && m.editedAt != null) {
          if (old.payload != null && m.payload == null) e2ee.forgetMessage(m.id);
          unawaited(ChatMedia.evict(m.conversationId, m.id, except: m.mediaKey));
          continue;
        }
        m.payload ??= old.payload;
        m.localPath ??= old.localPath;
        m.localPosterPath ??= old.localPosterPath;
        if (m.payload != null) m.undecryptable = false;
      }
      // Tras «Vaciar» el servidor devuelve la lista vacía y hay que soltar la caché.
      // Si trae la página reciente, se conservan los mensajes más antiguos que ya estaban en el teléfono.
      final keptOlder = list.isEmpty
          ? const <Message>[]
          : _messages.where((m) => m.id > 0 && m.id < list.first.id && !m.expired).toList();
      setState(() {
        _mergePetState(results[0].map['pet']);
        _conversation = conv;
        _rawConversation = Map<String, dynamic>.from(results[0].map);
        _applyPartnerPresence(conv);
        _messages
          ..clear()
          ..addAll(keptOlder)
          ..addAll(list);
        _dropHiddenActions();
        _older = keptOlder.isEmpty ? history.next : _older;
        _seenId = asInt(history.meta['seen_id'], conv.partnerLastReadId);
        _since = asStr(history.meta['now']);
        _loading = false;
        _error = null;
      });
      await _decrypt([..._messages, ...conv.pinned]);
      unawaited(_hydrateLocalMedia(_messages));
      await ChatCache.saveFromApi(
        conversationId: _id!,
        conversation: results[0].map,
        messages: [for (final m in _messages) if (m.raw != null) m.raw!],
        older: _older,
        since: asStr(history.meta['now']),
        seenId: asInt(history.meta['seen_id'], conv.partnerLastReadId),
      );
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
      final wasHidden = _conversation?.group?.hideActions ?? false;
      setState(() {
        _mergePetState(res.map['pet']);
        _conversation = conv;
        _dropHiddenActions();
      });
      _decrypt(conv.pinned);
      final hidden = conv.group?.hideActions ?? false;
      if (wasHidden && !hidden) {
        unawaited(_load(revalidate: true));
      } else {
        final cachedGroup = _rawConversation?['group'];
        final nextPerms = conv.group?.permissions ?? const <String, bool>{};
        final prevPerms = cachedGroup is Map ? GroupInfo.parsePermissions(cachedGroup['permissions']) : const <String, bool>{};
        if (cachedGroup is Map && (asBool(cachedGroup['hide_actions']) != hidden || nextPerms.entries.any((e) => prevPerms[e.key] != e.value))) {
          _rawConversation = Map<String, dynamic>.from(res.map);
          unawaited(ChatCache.saveFromApi(
            conversationId: conv.id,
            conversation: res.map,
            messages: [for (final m in _messages) if (m.raw != null) m.raw!],
            older: _older,
            since: _since,
            seenId: _seenId,
          ));
        }
      }
    } catch (_) {}
  }

  /// Quita de la lista los avisos de acciones si el grupo los oculta.
  void _dropHiddenActions() {
    if (_conversation?.group?.hideActions ?? false) _messages.removeWhere((m) => m.isGroupAction);
  }

  /// Refleja en el chat abierto los cambios de acciones del grupo que llegan en el sondeo. Devuelve true si ya recargó.
  bool _syncGroupActions(Map<String, dynamic> meta) {
    final group = _conversation?.group;
    if (group != null && meta['permissions'] is Map) {
      final next = GroupInfo.parsePermissions(meta['permissions']);
      if (next.entries.any((e) => group.permissions[e.key] != e.value)) {
        setState(() {
          group.permissions = next;
          if (!group.allows('stickers')) _gif = null;
        });
      }
    }
    if (group == null || meta['hide_actions'] == null) return false;
    final hide = asBool(meta['hide_actions']);
    final actionId = asInt(meta['group_action_id']);
    final previousAction = _groupActionId;
    if (actionId > previousAction) _groupActionId = actionId;
    if (hide != group.hideActions) {
      _lastActivity = DateTime.now();
      setState(() {
        group.hideActions = hide;
        _dropHiddenActions();
      });
      unawaited(hide ? _reloadConversation() : _load(revalidate: true));
      return true;
    }
    if (hide && actionId > previousAction) {
      _lastActivity = DateTime.now();
      unawaited(_reloadConversation());
      return true;
    }
    return false;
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
    if (id == null) return;
    var changed = false;
    for (final m in list.toList()) {
      final c = m.cipher;
      m.payload ??= e2ee.cached(m.id, c?.ciphertext);
      if (m.payload != null) {
        e2ee.remember(m.id, m.payload!.raw, c?.ciphertext);
        m.undecryptable = false;
      }
      if (c != null && m.payload == null && !m.undecryptable) {
        if (!e2ee.ready) continue;
        final p = await e2ee.open(id, m.id, c.epoch, m.senderId ?? 0, c.ciphertext);
        if (m.cipher?.ciphertext != c.ciphertext) continue;
        if (p != null) {
          m.payload = p;
        } else {
          m.undecryptable = true;
        }
        changed = true;
      }
      final r = m.reply;
      final rc = r?.cipher;
      if (r != null && rc != null && const {'Mensaje cifrado', 'Encrypted message', 'Mensagem criptografada'}.contains(r.text)) {
        if (!e2ee.ready) continue;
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
      final recording = res.meta['recording'] is List ? (res.meta['recording'] as List).map((e) => asStr(e)).where((n) => n.isNotEmpty).toList() : <String>[];
      final typingUsers = asList(res.meta['typing_users'], User.fromJson);
      final typingChanged = typing.join('|') != _othersTyping.join('|') || recording.join('|') != _othersRecording.join('|');
      final seePresence = context.read<AppState>().me?.setting('show_activity') ?? true;
      final nextOnline = seePresence &&
          ChatPresence.resolveOnline(
            isGroup: c?.isGroup ?? false,
            available: c?.available ?? false,
            serverOnline: res.meta.containsKey('online') ? asBool(res.meta['online']) : (c?.online ?? false),
          );
      final nextSeen = seePresence ? asDate(res.meta['last_seen_at']) : null;
      final onlineChanged = nextOnline != _online || (!nextOnline && c != null && nextSeen != c.lastSeenAt);
      if (fresh.isNotEmpty || updated.isNotEmpty || deleted.isNotEmpty || typingChanged) _lastActivity = DateTime.now();
      final hasDelta = fresh.isNotEmpty || updated.isNotEmpty || deleted.isNotEmpty || typingChanged || pinned.isNotEmpty || keyChanged || onlineChanged;
      final edited = <Message>[];
      if (hasDelta || asInt(res.meta['seen_id'], _seenId) != _seenId) {
        setState(() {
          _othersTyping = typing;
          _typingUsers = typingUsers;
          _othersRecording = recording;
          if (fresh.any((m) => !m.isMine)) {
            _ixAwaitingReply = false;
            _cancelIxTimers();
          }
          _messages.addAll(fresh);
          for (final m in _messages) {
            final change = updated[m.id];
            if (change != null && _applyChange(m, change)) edited.add(m);
            if (deleted.contains(m.id) && !m.deleted) m.markDeleted();
          }
          final pinnedIds = pinned.map((m) => m.id).toSet();
          for (final m in _messages) {
            m.pinned = pinnedIds.contains(m.id);
          }
          if (c != null) {
            c.pinned = pinned;
            if (res.meta.containsKey('disappear_seconds')) c.disappearSeconds = asInt(res.meta['disappear_seconds']);
            if (res.meta.containsKey('spam')) c.spam = asBool(res.meta['spam']);
            if (res.meta['theme'] is String) c.theme = res.meta['theme'] as String;
            if (res.meta['wallpaper'] is String) c.wallpaper = res.meta['wallpaper'] as String;
            if (res.meta['bubble_style'] is String) c.bubbleStyle = res.meta['bubble_style'] as String;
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
      } else {
        // Solo presencia/meta sin cambios visuales: no reconstruir toda la lista.
        _othersTyping = typing;
        _typingUsers = typingUsers;
        _othersRecording = recording;
        final now = asStr(res.meta['now']);
        if (now.isNotEmpty) _since = now;
        if (c != null) {
          _applyPartnerPresence(c, serverOnline: asBool(res.meta['online']), lastSeenAt: asDate(res.meta['last_seen_at']));
        }
      }
      if (keyChanged) e2ee.invalidate(_id!);
      if (typingChanged) _startPolling();
      if (fresh.isNotEmpty || pinned.isNotEmpty || edited.isNotEmpty) {
        _decrypt([...edited, ...fresh, ...pinned]).then((_) {
          if (edited.isNotEmpty && mounted) _persistCache();
        });
      }
      if (fresh.isNotEmpty) unawaited(_hydrateLocalMedia(fresh));
      if (hasDelta) _persistCache();
      if (fresh.any((m) => !m.isMine)) TxHaptic.message();
      if (_isGroup && !_syncGroupActions(res.meta) && fresh.any((m) => m.isSystem)) _reloadConversation();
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
        final clip = g.animation ?? PetEmoteMotions.parseClipFromGif(kind: g.kind, url: g.url) ?? PetEmoteMotions.clipFor(pack: pack, motionId: g.motion);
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

  /// Aplica un cambio del servidor. Devuelve true si el contenido se editó y hay que volver a cargarlo.
  bool _applyChange(Message m, Message change) {
    final before = m.editedAt;
    final after = change.editedAt;
    if (before != null && after != null && after.isBefore(before) && !change.deleted) return false;
    final same = m.sameContent(change);
    m.updateFrom(change);
    if (same || change.sameContent(m) == false || after == null || change.deleted) return false;
    if (m.cipher != null && m.payload == null) e2ee.forgetMessage(m.id);
    if (m.video != null || m.file != null) unawaited(ChatMedia.evict(m.conversationId, m.id, except: m.mediaKey));
    return true;
  }

  int _presenceDay = DateTime.now().day;

  void _dropExpired() {
    if (!mounted) return;
    final day = DateTime.now().day;
    if (day != _presenceDay) setState(() => _presenceDay = day);
    if (!_messages.any((m) => m.expired)) return;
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
        toast(
            context,
            source == ImageSource.camera
                ? tr('No se pudo abrir la cámara. Revisa el permiso.')
                : tr('No se pudo abrir la galería. Revisa el permiso de Fotos.'),
            error: true);
      }
      return;
    }
    if (file == null || !mounted) return;
    await _sendPhotoFile(file.path);
  }

  /// Galería propia de TREVIX (como en historias): fotos, videos, cámara y video.
  Future<void> _openLibrary() async {
    final photos = _allows('photos'), videos = _allows('videos');
    if (!photos && !videos) return;
    if (!videos) return _pickPhoto(ImageSource.camera);
    if (!photos) return _pickVideo(ImageSource.camera);
    final pick = await Navigator.of(context).push<GalleryPick>(
      CupertinoPageRoute(fullscreenDialog: true, builder: (_) => ChatMediaLibrary(recipient: _partnerName)),
    );
    if (pick == null || !mounted) return;
    await _sendChatMedia(MediaEditItem.fromPick(pick));
  }

  Future<void> _sendPhotoFile(String path) => _sendChatMedia(MediaEditItem(path: path));

  /// Edita antes de cifrar y enviar. Conserva el comentario y la vista temporal del chat.
  Future<void> _sendChatMedia(MediaEditItem item) async {
    if (!_allows(item.isVideo ? 'videos' : 'photos')) {
      toast(context, item.isVideo ? tr('Los miembros de este grupo no pueden enviar videos.') : tr('Los miembros de este grupo no pueden enviar fotos.'), error: true);
      return;
    }
    final options = ChatMediaOptions(
      viewSeconds: _options.viewSeconds,
      stickers: context.read<AppState>().feature('gifs'),
    );
    while (mounted) {
      final result = await editMedia(
        context,
        [item],
        maxSeconds: item.isVideo ? null : 300,
        chat: options,
        confirmLabel: tr('Enviar'),
      );
      if (result == null || result.isEmpty || !mounted) return;
      final edited = result.first;
      if (!edited.isVideo) {
        _sendOutgoingOptimistic(Outgoing(
          text: options.view == null ? options.caption : '',
          imagePath: edited.path,
          viewSeconds: options.view,
          replyTo: _replyTo?.id,
        ));
        return;
      }
      final size = await File(edited.path).length();
      if (!mounted) return;
      final maxBytes = options.view != null ? chatViewOnceVideoMaxBytes : chatVideoMaxBytes;
      if (size > maxBytes) {
        toast(
          context,
          options.view == null
              ? tr('El video pesa {size} MB y el máximo es 1 GB. Recórtalo para enviarlo.', {'size': (size / 1048576).round()})
              : tr('El video pesa {size} MB y el máximo es {max} MB.', {'size': (size / 1048576).round(), 'max': maxBytes ~/ 1048576}),
          error: true,
        );
        item = MediaEditItem(path: edited.path, isVideo: true);
        continue;
      }
      final info = await VideoTools.info(edited.path);
      final poster = options.view == null
          ? (edited.poster ?? await VideoTools.poster(edited.path, info.seconds))
          : null;
      if (!mounted) return;
      _sendOutgoingOptimistic(Outgoing(
        text: options.view == null ? options.caption : '',
        videoPath: edited.path,
        videoSeconds: (edited.seconds ?? info.seconds ?? 0).round(),
        videoWidth: info.width,
        videoHeight: info.height,
        posterPath: poster,
        viewSeconds: options.view,
        replyTo: _replyTo?.id,
      ));
      return;
    }
  }

  Future<void> _pickVideo(ImageSource source) async {
    XFile? file;
    try {
      file = await ImagePicker().pickVideo(
        source: source,
      );
    } catch (_) {
      if (mounted) {
        toast(
            context,
            source == ImageSource.camera
                ? tr('No se pudo abrir la cámara. Revisa el permiso.')
                : tr('No se pudo abrir la galería. Revisa el permiso de Fotos.'),
            error: true);
      }
      return;
    }
    if (file == null || !mounted) return;
    await _sendVideoFile(file.path);
  }

  Future<void> _sendVideoFile(String path) => _sendChatMedia(MediaEditItem(path: path, isVideo: true));

  Future<void> _pickGif() async {
    final gif = await pickGif(context, kind: 'favorites');
    if (gif != null && mounted) setState(() => _gif = gif);
  }

  Future<void> _pickEmoji() async {
    final allowStickers = context.read<AppState>().feature('gifs') && _allows('stickers');
    final pick = await pickChatKeyboard(
      context,
      pet: _pet,
      allowPet: !_isGroup && _id != null,
      allowStickers: allowStickers,
      onEmoji: _insertEmoji,
      input: _input,
      onSend: _send,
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
    _insertEmoji(emoji);
  }

  void _insertEmoji(String emoji) {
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
        builder: (ctx) => TxAlertDialog(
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
      if (_allows('photos')) ...[
        SheetAction(tr('Cámara'), CupertinoIcons.camera, () => _pickPhoto(ImageSource.camera)),
        SheetAction(tr('Foto de la galería'), CupertinoIcons.photo, () => _pickPhoto(ImageSource.gallery)),
      ],
      if (_allows('videos')) ...[
        SheetAction(tr('Grabar video'), CupertinoIcons.videocam, () => _pickVideo(ImageSource.camera)),
        SheetAction(tr('Video de la galería'), CupertinoIcons.film, () => _pickVideo(ImageSource.gallery)),
      ],
      if (state.feature('gifs') && _allows('stickers')) SheetAction(tr('GIF y stickers'), CupertinoIcons.smiley, _pickGif),
      if (_allows('polls')) SheetAction(tr('Encuesta'), CupertinoIcons.chart_bar_square, _composePoll),
      if (!_isGroup && _user != null) SheetAction(tr('Regalo'), CupertinoIcons.gift, _sendGift),
      SheetAction(tr('Ubicación actual'), CupertinoIcons.location, _sendLocation),
    ]);
  }

  Future<void> _composePoll() async {
    final question = EmojiEditingController();
    final options = [EmojiEditingController(), EmojiEditingController()];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setLocal) {
          return TxAlertDialog(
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
                    onPressed: () => setLocal(() => options.add(EmojiEditingController())),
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

  int get _voiceMax => context.read<AppState>().limit('voice_max_seconds', 300);
  int get _voiceMin => context.read<AppState>().limit('voice_min_seconds', 1);

  Future<void> _startRecording() async {
    if (_recording || _sending || !_allows('voice')) return;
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
    _signalPresence('recording');
    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final start = _recordStart;
      if (!mounted || start == null) return;
      final seconds = DateTime.now().difference(start).inSeconds;
      if (seconds != _recordSeconds) setState(() => _recordSeconds = seconds);
      if (seconds >= 2) _signalPresence('recording');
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
    _signalPresence('none');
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
    final raw = _input.text.trim();
    final cleaned = TwemojiCatalog.sanitize(raw);
    if (cleaned != raw && mounted) {
      toast(context, tr('Solo puedes usar emojis del teclado TREVIX.'));
      _input.value = TextEditingValue(text: cleaned, selection: TextSelection.collapsed(offset: cleaned.length));
    }
    final text = cleaned.trim();
    final gif = _gif;
    final voice = _voicePath;
    if (_recording) return;
    if (gif == null && voice == null && text.isNotEmpty && (_id != null || (_user?.username ?? '').isNotEmpty)) {
      _input.clear();
      _sendOptimistic(text);
      return;
    }
    if (text.isEmpty && gif == null && voice == null) return;
    if (voice != null) await songPlayer.stop('voice-draft');
    final out = Outgoing(
      text: voice != null ? '' : text,
      gif: gif,
      voicePath: voice,
      voiceSeconds: _voiceSeconds,
      voiceOnce: voice != null && _voiceOnce,
      replyTo: _replyTo?.id,
    );
    if (voice == null) _input.clear();
    setState(() {
      _gif = null;
      _voicePath = null;
      _voiceOnce = false;
    });
    _sendOutgoingOptimistic(out);
  }

  // ---------- Envío optimista (texto + media) ----------

  /// El texto aparece al instante en el chat y se envía en orden en segundo plano, sin bloquear el teclado.
  void _sendOptimistic(String text) {
    final reply = _replyTo;
    _sendOutgoingOptimistic(Outgoing(text: text, replyTo: reply?.id));
  }

  void _sendOutgoingOptimistic(Outgoing out) {
    final reply = _replyTo;
    final id = --_pendingSeq;
    final m = Message(
      id: id,
      conversationId: _id ?? 0,
      senderId: _myId,
      isMine: true,
      body: out.voicePath != null ? '' : out.text,
      createdAt: DateTime.now(),
      gif: out.gif,
      imageUrl: null,
      video: out.videoPath == null
          ? null
          : MessageVideo(
              url: Uri.file(out.videoPath!).toString(),
              duration: out.videoSeconds,
              width: out.videoWidth > 0 ? out.videoWidth : null,
              height: out.videoHeight > 0 ? out.videoHeight : null,
              posterUrl: out.posterPath != null ? Uri.file(out.posterPath!).toString() : null,
            ),
      voice: out.voicePath == null ? null : VoiceNote(url: Uri.file(out.voicePath!).toString(), duration: out.voiceSeconds),
      reply: reply == null ? null : MessageReply(id: reply.id, senderId: reply.senderId, senderName: _nameOf(reply), isMine: reply.isMine, text: reply.summary),
      viewOnce: out.viewOnce ? ViewOnce(seconds: out.viewSeconds) : null,
    )
      ..pending = true
      ..uploadProgress = (out.imagePath != null || out.videoPath != null || out.voicePath != null) ? 0 : null
      ..localPath = out.imagePath ?? out.videoPath ?? out.voicePath
      ..localPosterPath = out.posterPath;
    if (out.imagePath != null) {
      m.imageUrl = Uri.file(out.imagePath!).toString();
    }
    setState(() {
      _replyTo = null;
      _pending.add(m);
      _pendingOut[id] = out;
      _bubbleEntrance.add(m.id);
    });
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    unawaited(ChatOutbox.enqueue(OutboxItem(
      clientId: id,
      conversationId: _id ?? 0,
      toUsername: _id == null ? _user?.username : null,
      chatEncrypted: _conversation?.e2ee ?? false,
      myId: _myId,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      out: out,
    )));
    _enqueue(m, out);
  }

  void _enqueue(Message m, Outgoing out) {
    _sendQueue = _sendQueue.then((_) => _deliverPending(m, out)).catchError((_) {});
  }

  Future<void> _deliverPending(Message m, Outgoing out) async {
    if (!mounted || !_pending.contains(m)) return;
    if (!NetworkStatus.instance.online) {
      setState(() {
        m.pending = false;
        m.failed = true;
        m.uploadProgress = null;
      });
      return;
    }
    try {
      setState(() {
        m.pending = true;
        m.failed = false;
        if (out.imagePath != null || out.videoPath != null || out.voicePath != null) m.uploadProgress = 0;
      });
      final sent = await ChatSender.send(
        conversationId: _id,
        to: _id == null ? _user?.username : null,
        chatEncrypted: _conversation?.e2ee ?? false,
        myId: _myId,
        out: out,
        onProgress: (p) {
          if (!mounted || !_pending.contains(m)) return;
          final next = p.clamp(0.0, 1.0);
          final prev = m.uploadProgress ?? 0;
          // Throttle: evita setState por cada chunk (puede congelar la UI / ANR).
          if (next < 1 && (next - prev) < 0.04) return;
          setState(() => m.uploadProgress = next);
        },
      );
      final message = sent.message;
      if (!mounted) return;
      await ChatOutbox.remove(m.id);
      final pendingKey = _keys.remove(m.id);
      setState(() {
        _pending.remove(m);
        _pendingOut.remove(m.id);
        if (message != null && !_messages.any((x) => x.id == message.id)) {
          if (m.localPath != null) {
            message.localPath = m.localPath;
            message.localPosterPath = m.localPosterPath;
          }
          if (pendingKey != null) _keys[message.id] = pendingKey;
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
      setState(() {
        m.pending = false;
        m.failed = true;
        m.uploadProgress = null;
      });
      if (await ensureE2ee(context) && mounted) _retryPending(m, out);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        m.pending = false;
        m.failed = true;
        m.uploadProgress = null;
      });
      if (e is ApiException && e.status != 0) toastError(context, e);
    }
  }

  void _retryPending(Message m, Outgoing out) {
    setState(() {
      m.pending = true;
      m.failed = false;
      m.uploadProgress = (out.imagePath != null || out.videoPath != null || out.voicePath != null) ? 0 : null;
    });
    _enqueue(m, out);
  }

  Future<void> _pendingMenu(Message m) async {
    final out = _pendingOut[m.id] ?? Outgoing(text: m.body ?? '', replyTo: m.reply?.id);
    await actionSheet(context, [
      SheetAction(tr('Reintentar'), CupertinoIcons.arrow_clockwise, () => _retryPending(m, out)),
      if ((m.body ?? '').isNotEmpty) SheetAction(tr('Copiar'), CupertinoIcons.doc_on_doc, () => Clipboard.setData(ClipboardData(text: m.body ?? ''))),
      SheetAction(tr('Descartar'), CupertinoIcons.trash, () {
        setState(() {
          _pending.remove(m);
          _pendingOut.remove(m.id);
        });
        unawaited(ChatOutbox.remove(m.id));
      }, destructive: true),
    ]);
  }

  Future<void> _restoreOutboxBubbles() async {
    final cid = _id;
    if (cid == null) return;
    final items = await ChatOutbox.forConversation(cid);
    if (!mounted || items.isEmpty) return;
    for (final item in items) {
      if (_pending.any((m) => m.id == item.clientId) || _pendingOut.containsKey(item.clientId)) continue;
      final out = item.out;
      final m = Message(
        id: item.clientId,
        conversationId: cid,
        senderId: _myId,
        isMine: true,
        body: out.voicePath != null ? '' : out.text,
        createdAt: DateTime.fromMillisecondsSinceEpoch(item.createdAtMs),
        gif: out.gif,
        video: out.videoPath == null
            ? null
            : MessageVideo(
                url: Uri.file(out.videoPath!).toString(),
                duration: out.videoSeconds,
                width: out.videoWidth > 0 ? out.videoWidth : null,
                height: out.videoHeight > 0 ? out.videoHeight : null,
                posterUrl: out.posterPath != null ? Uri.file(out.posterPath!).toString() : null,
              ),
        voice: out.voicePath == null ? null : VoiceNote(url: Uri.file(out.voicePath!).toString(), duration: out.voiceSeconds),
      )
        ..pending = !NetworkStatus.instance.online
        ..failed = !NetworkStatus.instance.online
        ..localPath = out.imagePath ?? out.videoPath ?? out.voicePath
        ..localPosterPath = out.posterPath;
      if (out.imagePath != null) m.imageUrl = Uri.file(out.imagePath!).toString();
      if (item.clientId < _pendingSeq) _pendingSeq = item.clientId;
      setState(() {
        _pending.add(m);
        _pendingOut[m.id] = out;
      });
      if (NetworkStatus.instance.online) _enqueue(m, out);
    }
  }

  Future<void> _flushOutbox() async {
    if (!NetworkStatus.instance.online) return;
    for (final m in List<Message>.from(_pending)) {
      if (!m.failed && !m.pending) continue;
      final out = _pendingOut[m.id];
      if (out == null) continue;
      _retryPending(m, out);
    }
    if (_id != null) await _restoreOutboxBubbles();
  }

  /// Separador de fecha estilo iOS: pastilla clara sobre fondos con wallpaper en modo claro.
  Widget _chatDateChip(DateTime? at, bool onWallpaper) {
    final label = chatDateDivider(at);
    if (!Appearance.instance.liquidGlass) {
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Tx.isDark ? Tx.surface3 : Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(Tx.isDark ? 40 : 22), blurRadius: 1, offset: const Offset(0, 1))],
      ),
      child: Text(label, style: Tx.body(12, weight: FontWeight.w600, color: Tx.muted)),
    );
    }
    final darkText = !Tx.isDark;
    return ChatGlass(
      radius: 14,
      backdrop: false,
      tint: onWallpaper != Tx.isDark
          ? (darkText ? Tx.alpha(Colors.white, .75) : Tx.alpha(Tx.surface1, .75))
          : (darkText ? Tx.alpha(Colors.white, .45) : Tx.alpha(Tx.surface1, .35)),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Text(
        label,
        style: Tx.body(11.5, weight: FontWeight.w600, color: darkText ? Tx.text : Colors.white),
      ),
    );
  }

  String _pendingStatusLabel(Message m) {
    if (m.failed) return tr('No se envió · Toca para reintentar');
    final out = _pendingOut[m.id];
    final pct = m.uploadProgress;
    final pctLabel = pct == null ? '' : ' ${(pct * 100).clamp(0, 99).round()}%';
    if (out?.videoPath != null) return '${tr('Enviando video…')}$pctLabel';
    if (out?.voicePath != null) return '${tr('Enviando audio…')}$pctLabel';
    if (out?.imagePath != null) return '${tr('Enviando…')}$pctLabel';
    if (out?.gif != null) return tr('Enviando…');
    return tr('Enviando…');
  }

  Widget _pendingRow(Message m, ChatPalette palette, bool onWallpaper) {
    final color = m.failed ? Tx.danger : (onWallpaper ? (Tx.isDark ? Colors.white70 : const Color(0xFFE9EDEF)) : Tx.subtle);
    final out = _pendingOut[m.id] ?? Outgoing(text: m.body ?? '', replyTo: m.reply?.id);
    return KeyedSubtree(
      key: _keyFor(m.id),
      child: Column(children: [
        Opacity(
          opacity: m.failed ? 1 : .94,
          child: ChatBubble(
            message: m,
            palette: palette,
            bubbleStyle: _conversation?.bubbleStyle ?? 'classic',
            linkPreview: _linkPreviewFor(m),
            first: true,
            last: true,
            avatarSlot: _isGroup,
            showAvatar: false,
            isIx: _isIxChat,
            replyName: (r) => r.isMine ? tr('Tú') : r.senderName,
            onLongPress: () {
              if (m.failed) _pendingMenu(m);
            },
          ),
        ),
        if (m.uploadProgress != null && !m.failed && (m.video == null || m.viewOnce != null) && !ChatImage.shows(m))
          Padding(
            padding: const EdgeInsets.only(left: 48, right: 12, top: 4),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: m.uploadProgress!.clamp(0.02, 1),
                minHeight: 3,
                backgroundColor: Tx.surface4,
                color: Tx.purple500,
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            onTap: m.failed ? () => _retryPending(m, out) : null,
            child: Padding(
              padding: const EdgeInsets.only(top: 3, right: 4, bottom: 2),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(m.failed ? CupertinoIcons.exclamationmark_circle : CupertinoIcons.clock, size: 13, color: color),
                const SizedBox(width: 3),
                Text(_pendingStatusLabel(m), style: Tx.body(11, color: color)),
              ]),
            ),
          ),
        ),
      ]),
    );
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

  bool _canDeleteForAll(Message m) => !m.deleted && (m.isMine || (_isGroup && (_conversation?.group?.canModerate ?? false)));

  /// En los grupos privados, quien no es administrador no saca fotos, videos ni audios del grupo: solo reenvía dentro.
  bool get _canShareOut => !_isGroup || (_conversation?.group?.canShareOut ?? true);

  void _openForward(List<Message> messages) {
    final c = _conversation;
    push(
      context,
      ForwardScreen(
        messages: messages,
        max: _options.maxForward,
        onlyGroup: !_canShareOut && c != null ? c : null,
      ),
    );
  }

  // ---------- Selección múltiple ----------

  static const _maxSelected = 30;
  bool _selecting = false;
  final Set<int> _selected = {};

  bool _selectable(Message m) => !m.isSystem && !m.pending;

  void _startSelect(Message m) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() {
      _selecting = true;
      _selected
        ..clear()
        ..add(m.id);
    });
  }

  void _toggleSelect(Message m) {
    if (!_selectable(m)) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (!_selected.remove(m.id)) {
        if (_selected.length >= _maxSelected) {
          toast(context, tr('Puedes seleccionar hasta {n} mensajes.', {'n': _maxSelected}), error: true);
          return;
        }
        _selected.add(m.id);
      }
    });
  }

  void _endSelect() => setState(() {
        _selecting = false;
        _selected.clear();
      });

  /// Seleccionados en el orden del chat.
  List<Message> get _selectedMessages => _messages.where((m) => _selected.contains(m.id)).toList();

  void _forwardSelected() {
    final list = _selectedMessages;
    final ok = list.where(_forwardable).toList();
    if (ok.isEmpty) {
      toast(context, tr('Estos mensajes no se pueden reenviar.'), error: true);
      return;
    }
    if (ok.length < list.length) toast(context, tr('Algunos mensajes no se pueden reenviar y se omitirán.'));
    _endSelect();
    _openForward(ok);
  }

  void _copySelected() {
    final list = _selectedMessages.where((m) => m.text.isNotEmpty && m.viewOnce == null).toList();
    if (list.isEmpty) {
      toast(context, tr('No hay texto para copiar.'), error: true);
      return;
    }
    final text = list.length == 1
        ? list.first.text
        : list.map((m) {
            final at = m.createdAt == null ? '' : '[${chatClock12(m.createdAt)}] ';
            return '$at${_nameOf(m)}: ${m.text}';
          }).join('\n');
    Clipboard.setData(ClipboardData(text: text));
    toast(context, list.length == 1 ? tr('Mensaje copiado.') : tr('{n} mensajes copiados.', {'n': list.length}));
    _endSelect();
  }

  Future<void> _hideSelected() async {
    final list = _selectedMessages;
    if (list.isEmpty) return;
    final canAll = list.every(_canDeleteForAll);
    String? choice;
    await actionSheet(
      context,
      [
        if (canAll) SheetAction(tr('Eliminar para todos'), CupertinoIcons.trash, () => choice = 'all', destructive: true),
        SheetAction(tr('Eliminar para mí'), CupertinoIcons.eye_slash, () => choice = 'me', destructive: true),
      ],
      title: list.length == 1 ? tr('Eliminar mensaje') : tr('Eliminar {n} mensajes', {'n': list.length}),
    );
    if (choice == null || !mounted) return;
    var failed = 0;
    for (final m in list) {
      try {
        if (choice == 'all') {
          await api.delete('messages/${m.id}');
          if (mounted) setState(m.markDeleted);
        } else {
          await api.post('messages/${m.id}/hide');
          if (mounted) setState(() => _messages.removeWhere((x) => x.id == m.id));
        }
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    final ids = list.map((m) => m.id).toSet();
    setState(() {
      _conversation?.pinned = [...?_conversation?.pinned.where((p) => !ids.contains(p.id))];
      if (ids.contains(_replyTo?.id)) _replyTo = null;
    });
    if (failed > 0) toast(context, tr('No se pudieron eliminar {n} mensajes.', {'n': failed}), error: true);
    _endSelect();
  }

  Widget _selectionBar() {
    final list = _selectedMessages;
    final n = list.length;
    final canForward = n > 0 && list.any(_forwardable);
    final canCopy = n > 0 && list.any((m) => m.text.isNotEmpty && m.viewOnce == null);
    Widget action(IconData icon, String label, VoidCallback? onTap, {bool danger = false}) {
      final color = onTap == null ? Tx.subtle : (danger ? Tx.danger : Tx.accent);
      return Expanded(
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(vertical: 8),
          onPressed: onTap,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 23, color: color),
            const SizedBox(height: 3),
            Text(label, style: Tx.body(11.5, weight: FontWeight.w600, color: color)),
          ]),
        ),
      );
    }

    return Padding(
      padding: Appearance.instance.liquidGlass ? EdgeInsets.fromLTRB(8, 4, 8, 6 + MediaQuery.of(context).padding.bottom) : EdgeInsets.zero,
      child: ChatGlass(
        radius: 24,
        refraction: true,
        tint: _headerTint(ChatWallpaper.resolve(_conversation?.wallpaper)),
        original: (child) => ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
              decoration: BoxDecoration(color: Tx.alpha(Tx.bg, .86), border: Border(top: BorderSide(color: Tx.border))),
              child: child,
            ),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.only(top: 2),
          child: Row(children: [
            action(CupertinoIcons.arrowshape_turn_up_right, tr('Reenviar'), canForward ? _forwardSelected : null),
            action(CupertinoIcons.doc_on_doc, tr('Copiar'), canCopy ? _copySelected : null),
            action(CupertinoIcons.trash, tr('Eliminar'), n > 0 ? _hideSelected : null, danger: true),
          ]),
        ),
      ),
    );
  }

  /// En modo selección la fila entera marca o desmarca el mensaje (la burbuja deja de recibir toques).
  Widget _withSelection(Message m, Widget bubble) {
    if (!_selecting) return bubble;
    final on = _selected.contains(m.id);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggleSelect(m),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 1),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(Tx.radiusMd), color: on ? Tx.alpha(Tx.purple, Tx.isDark ? .14 : .08) : Colors.transparent),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Padding(padding: const EdgeInsets.only(right: 8), child: _selectDot(on)),
          Expanded(child: IgnorePointer(child: bubble)),
        ]),
      ),
    );
  }

  Widget _selectDot(bool on) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: on ? Tx.brand : null,
        border: on ? null : Border.all(color: Tx.borderStrong, width: 1.6),
      ),
      child: on ? const Icon(CupertinoIcons.checkmark, size: 14, color: Colors.white) : null,
    );
  }

  String _nameOf(Message m) => m.isMine ? tr('Tú') : (_isGroup ? (m.sender?.displayName ?? tr('Alguien')) : _partnerName);

  void _reply(Message m) {
    if (m.deleted || !_canWrite || m.isSystem) return;
    setState(() => _replyTo = m);
    _focus.requestFocus();
  }

  Future<void> _notSpam(Conversation c) async {
    try {
      final res = await api.post('conversations/bulk', {'ids': [c.id], 'action': 'unspam'});
      if (!mounted) return;
      setState(() => c.spam = false);
      toast(context, '${res.map['message'] ?? tr('Listo.')}');
    } catch (e) {
      if (mounted) toastError(context, e);
    }
  }

  bool _canEdit(Message m) {
    if (!m.isMine || m.deleted || m.isSystem || m.encrypted || m.pending || m.context == 'auto_reply') return false;
    if (m.gif != null || m.imageUrl != null || m.voice != null || m.video != null || m.viewOnce != null || m.poll != null) return false;
    if ((m.body ?? '').trim().isEmpty) return false;
    return true;
  }

  Future<void> _editMessage(Message m) async {
    if (_id == null || !_canEdit(m)) return;
    final controller = EmojiEditingController(text: m.body ?? '');
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => TxAlertDialog(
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

  // ---------- Videos ----------

  ChatVideoHost _videoHost() => ChatVideoHost(
        nameOf: _nameOf,
        allowSave: _canShareOut,
        canForward: _forwardable,
        onReply: _canWrite
            ? (m) {
                if (mounted) _reply(m);
              }
            : null,
        onForward: (m) {
          if (mounted) _openForward([m]);
        },
        onEdit: _canWrite ? _editVideo : null,
      );

  Future<void> _openVideo(Message m, Duration position, Rect? origin) async {
    final first = _messages.isEmpty ? m.id : _messages.first.id;
    final gallery = ChatVideoGallery(_messages, m, olderThan: _older != null ? first : null);
    final jump = await openChatVideos(context, gallery: gallery, host: _videoHost(), position: position, origin: origin);
    if (!mounted) return;
    setState(() {});
    if (jump != null) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (mounted) _jumpTo(jump);
    }
  }

  bool _canEditVideo(Message m) => _id != null && _canWrite && _allows('videos') && canEditChatVideo(m);

  Future<Message?> _editVideo(BuildContext from, Message original) async {
    final m = _messages.where((x) => x.id == original.id).firstOrNull ?? original;
    if (!_canEditVideo(m) || !from.mounted) return null;
    if (m.encrypted && !e2ee.ready && !await ensureE2ee(from)) return null;
    if (!mounted || !from.mounted) return null;
    Directory? work;
    try {
      final source = await chatVideoTask(from, tr('Preparando el video…'), (_) async {
        final file = await chatVideoFile(m);
        final mime = ChatMedia.mimeFor(file.path);
        final ext = mime.startsWith('video/') ? ChatMedia.extFor(mime) : 'mp4';
        work = await (await getTemporaryDirectory()).createTemp('edit_video_');
        return (await file.copy('${work!.path}/video.$ext')).path;
      });
      if (!mounted || !from.mounted) return null;
      final options = ChatMediaOptions(stickers: context.read<AppState>().feature('gifs'), caption: m.text, editing: true);
      var item = MediaEditItem(path: source, isVideo: true);
      while (from.mounted) {
        final result = await editMedia(from, [item], chat: options, confirmLabel: tr('Guardar'));
        if (result == null || result.isEmpty || !mounted || !from.mounted) return null;
        final edited = result.first;
        final caption = options.caption.trim();
        if (edited.path == source && caption == m.text.trim()) return null;
        final size = await File(edited.path).length();
        if (!mounted || !from.mounted) return null;
        if (size > chatVideoMaxBytes) {
          toast(from, tr('El video pesa {size} MB y el máximo es 1 GB. Recórtalo para enviarlo.', {'size': (size / 1048576).round()}), error: true);
          item = MediaEditItem(path: edited.path, isVideo: true);
          continue;
        }
        final updated = await chatVideoTask(from, tr('Guardando video…'), (progress) async {
          final info = await VideoTools.info(edited.path);
          final poster = edited.poster ?? await VideoTools.poster(edited.path, info.seconds);
          return ChatSender.replaceVideo(m, myId: _myId, onProgress: progress, out: Outgoing(
            text: caption,
            videoPath: edited.path,
            videoSeconds: (edited.seconds ?? info.seconds ?? 0).round(),
            videoWidth: info.width,
            videoHeight: info.height,
            posterPath: poster,
          ));
        });
        m.updateFrom(updated);
        if (!identical(m, original)) original.updateFrom(updated);
        if (mounted) {
          final i = _messages.indexWhere((x) => x.id == m.id);
          setState(() {
            if (i >= 0 && !identical(_messages[i], m)) _messages[i].updateFrom(updated);
            final c = _conversation;
            for (final p in c?.pinned ?? const <Message>[]) {
              if (p.id == m.id) p.updateFrom(updated);
            }
          });
          _persistCache();
        }
        if (from.mounted) toast(from, tr('Video actualizado.'));
        return original;
      }
      return null;
    } catch (e) {
      if (from.mounted) toastError(from, e);
      return null;
    } finally {
      final dir = work;
      if (dir != null) {
        // El reproductor del editor se libera unos instantes después.
        Future<void>.delayed(const Duration(seconds: 2), () async {
          try {
            await dir.delete(recursive: true);
          } catch (_) {}
        });
      }
    }
  }

  void _messageMenu(Message m) {
    if (m.isSystem || _id == null) return;
    final text = m.text;
    final pinLabel = _isGroup ? (m.pinned ? tr('Quitar de destacados') : tr('Destacar')) : (m.pinned ? tr('Dejar de fijar') : tr('Fijar'));
    final actions = <SheetAction>[
      if (!m.deleted && _canWrite) SheetAction(tr('Responder'), CupertinoIcons.reply, () => _reply(m)),
      if (_canEdit(m)) SheetAction(tr('Editar'), CupertinoIcons.pencil, () => _editMessage(m)),
      if (_canEditVideo(m)) SheetAction(tr('Editar video'), CupertinoIcons.slider_horizontal_3, () => _editVideo(context, m)),
      if (_forwardable(m))
        SheetAction(
          _canShareOut ? tr('Reenviar…') : tr('Reenviar en este grupo…'),
          CupertinoIcons.arrowshape_turn_up_right,
          () => _openForward([m]),
        ),
      SheetAction(tr('Seleccionar'), CupertinoIcons.checkmark_circle, () => _startSelect(m)),
      if (text.isNotEmpty && m.viewOnce == null)
        SheetAction(tr('Copiar'), CupertinoIcons.doc_on_doc, () {
          Clipboard.setData(ClipboardData(text: text));
          toast(context, tr('Mensaje copiado.'));
        }),
      if (!m.deleted && _allows('pin_messages')) SheetAction(pinLabel, m.pinned ? CupertinoIcons.pin_slash : CupertinoIcons.pin, () => _pin(m, !m.pinned)),
      if (m.isMine && !m.deleted) SheetAction(tr('Info'), CupertinoIcons.info_circle, () => push(context, MessageInfoScreen(message: m, isGroup: _isGroup))),
      if (!m.deleted && _allows('reactions')) SheetAction(tr('Personalizar reacciones rápidas'), CupertinoIcons.slider_horizontal_3, _editQuickReactions),
      SheetAction(tr('Eliminar para mí'), CupertinoIcons.eye_slash, () => _hide(m)),
      if (_canDeleteForAll(m)) SheetAction(tr('Eliminar para todos'), CupertinoIcons.trash, () => _deleteForAll(m), destructive: true),
      if (!m.isMine && !m.deleted) SheetAction(tr('Reportar mensaje'), CupertinoIcons.flag, () => showReportSheet(context, 'message', m.id), destructive: true),
    ];
    final ixMine = _isIxChat && m.isMine;
    showMessageFocusSheet(
      context,
      previewTitle: _nameOf(m),
      previewBody: m.summary,
      mine: m.isMine,
      bubbleGradient: ixMine ? Tx.brand : null,
      bubbleColor: m.isMine ? ChatPalette.outgoingBubble(_palette) : ChatPalette.incomingBubble(onWallpaper: false, palette: _palette),
      bubbleText: ixMine ? Colors.white : (m.isMine ? ChatPalette.outgoingForeground(_palette) : ChatPalette.incomingForeground()),
      time: m.createdAt == null ? null : chatClock12(m.createdAt),
      reactionBar: m.deleted || !_allows('reactions')
          ? const []
          : [
              for (final e in _options.reactions)
                ReactionOption(
                  emoji: e,
                  selected: m.myReaction == e,
                  onTap: () {
                    Navigator.pop(context);
                    _react(m, e);
                  },
                ),
              ReactionOption(
                icon: CupertinoIcons.add,
                onTap: () async {
                  Navigator.pop(context);
                  final emoji = await pickEmoji(context);
                  if (emoji != null) _react(m, emoji);
                },
              ),
            ],
      actions: actions,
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
    if (!TwemojiCatalog.isAllowed(emoji)) {
      if (mounted) toast(context, tr('Solo puedes usar emojis del teclado TREVIX.'));
      return;
    }
    final remove = m.myReaction == emoji;
    if (!remove && !_allows('reactions')) return;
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
    final host = _videoHost();
    ChatVideoHost.attach(c.id, host);
    final result = await push<ChatInfoResult>(context, ChatInfoScreen(conversation: c));
    ChatVideoHost.detach(c.id, host);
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
              trailing: !_allows('pin_messages') ? null : IconButton(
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

  /// «escribiendo…» / «grabando audio…» en los chats privados; en los grupos, quién.
  String? _typingText() {
    final recording = _othersRecording;
    if (recording.isNotEmpty) {
      if (!_isGroup) return tr('grabando audio…');
      if (recording.length == 1) return tr('{name} está grabando audio…', {'name': recording.first});
      return tr('Varias personas están grabando audio…');
    }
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
    if (seePresence && c.available && !c.blocked) {
      if (_online) return tr('en línea');
      final seen = c.lastSeenAt;
      if (seen != null) return lastSeenLabel(seen);
    }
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
      child: Padding(
        padding: Appearance.instance.liquidGlass ? const EdgeInsets.fromLTRB(8, 4, 8, 4) : EdgeInsets.zero,
        child: ChatGlass(
          radius: 18,
          tint: _headerTint(ChatWallpaper.resolve(_conversation?.wallpaper)),
          original: (child) => Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(color: Tx.surface2, border: Border(bottom: BorderSide(color: Tx.border))),
            child: child,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(children: [
            Icon(CupertinoIcons.checkmark_alt_circle, size: 14, color: _palette.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                n == 1 ? tr('1 mensaje enviado sin leer') : tr('{n} mensajes enviados sin leer', {'n': n}),
                style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.onGlassMuted),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Color? _headerTint(String wallpaper) {
    final lightForeground = ChatWallpaper.usesLightForeground(wallpaper);
    if (!Tx.isDark && lightForeground) return Tx.alpha(Colors.white, .5);
    if (Tx.isDark && !lightForeground) return Tx.alpha(Tx.surface1, .5);
    return null;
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
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) _endSelect();
      },
      child: Scaffold(
      extendBodyBehindAppBar: Appearance.instance.liquidGlass,
      appBar: _selecting
          ? GlassBar(
              liquid: true,
              liquidTitle: true,
              liquidTint: _headerTint(resolvedWallpaper),
              showBack: false,
              leading: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                onPressed: _endSelect,
                child: Text(tr('Cancelar'), style: Tx.body(16, color: accent)),
              ),
              title: _selected.isEmpty
                  ? tr('Seleccionar mensajes')
                  : (_selected.length == 1 ? tr('1 seleccionado') : tr('{n} seleccionados', {'n': _selected.length})),
            )
          : GlassBar(
        liquid: true,
        liquidTitle: true,
        liquidTint: _headerTint(resolvedWallpaper),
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
                              : Text(_partnerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(16.5, weight: FontWeight.w600)),
                        ),
                        if ((!(c?.isGroup ?? true) && (_user?.isVerified ?? false)) || ((c?.isGroup ?? false) && (c?.group?.isVerified ?? false))) ...[const SizedBox(width: 4), const VerifiedBadge(size: 14)],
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
                            duration: Appearance.motionReduced(context) ? Duration.zero : const Duration(milliseconds: 220),
                            switchInCurve: Curves.easeOutCubic,
                            layoutBuilder: (current, previous) => Stack(
                              alignment: Alignment.centerLeft,
                              children: [...previous, if (current != null) current],
                            ),
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position: Tween(begin: const Offset(0, .35), end: Offset.zero).animate(anim),
                                child: child,
                              ),
                            ),
                            child: Text(
                              isIx ? (ixThinking ? tr('IX está pensando…') : tr('Asistente IA oficial · 24/7')) : _subtitle(),
                              key: ValueKey(isIx ? '$ixThinking' : _subtitle()),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Tx.body(
                                12,
                                weight: (isIx ? ixThinking : _othersTyping.isNotEmpty) ? FontWeight.w600 : FontWeight.w400,
                                color: isIx
                                    ? (ixThinking ? Tx.accent : Tx.onGlassMuted)
                                    : (_othersTyping.isNotEmpty
                                        ? accent
                                        : (_online && !_isGroup ? Tx.success : (Appearance.instance.liquidGlass ? Tx.onGlassMuted : Tx.subtle))),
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
                icon: Icon(CupertinoIcons.phone, color: accent, size: 24),
              ),
          ],
          if (c != null)
            IconButton(
              onPressed: _openInfo,
              tooltip: tr('Información del chat'),
              icon: Icon(CupertinoIcons.info_circle, color: accent, size: 25),
            ),
        ],
      ),
      body: Builder(builder: (context) {
      final glass = Appearance.instance.liquidGlass;
      final top = glass ? MediaQuery.paddingOf(context).top : 0.0;
      final hasBanners = (c?.pinned ?? const []).isNotEmpty ||
          (!isIx && _unreadSent > 0) ||
          (!isIx && _pet != null && _pet!.isInvite);
      final hasMessages = !_loading && _error == null &&
          !(_messages.isEmpty && _pending.isEmpty && _othersTyping.isEmpty && !_ixAwaitingReply);
      final underHeader = glass && !hasBanners && hasMessages;
      _messageTopInset = underHeader ? top : 0;
      final floating = glass && hasMessages;
      _messageBottomInset = floating ? _dockHeight : 0;
      return Stack(
        fit: StackFit.expand,
        children: [
          if (glass)
          Positioned.fill(
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: isIx && resolvedWallpaper == 'none'
                  ? Tx.overlay
                  : Tx.overlay.copyWith(
                      statusBarIconBrightness: ChatWallpaper.usesLightForeground(resolvedWallpaper) ? Brightness.light : Brightness.dark,
                      statusBarBrightness: ChatWallpaper.usesLightForeground(resolvedWallpaper) ? Brightness.dark : Brightness.light,
                    ),
              child: isIx && resolvedWallpaper == 'none'
                  ? const _IxBackdrop(child: SizedBox.expand())
                  : ChatWallpaper(name: resolvedWallpaper, child: const SizedBox.expand()),
            ),
          ),
          Column(children: [
            if (glass && !underHeader) SizedBox(height: top),
            if ((c?.pinned ?? const []).isNotEmpty) _pinnedBanner(c!.pinned),
            if (!isIx && _unreadSent > 0) _unreadSentBanner(),
            if (!isIx && _pet != null && _pet!.isInvite) PetInviteCard(pet: _pet!, onAccept: _acceptPet, onDecline: _declinePet),
            Expanded(
              child: _dockLayout(
                floating: floating,
                body: glass
                    ? _body()
                    : (isIx && resolvedWallpaper == 'none' ? _IxBackdrop(child: _body()) : ChatWallpaper(name: resolvedWallpaper, child: _body())),
                dock: [
                  if (blocked != null && !_selecting)
                    Padding(
                      padding: glass ? EdgeInsets.fromLTRB(8, 4, 8, 6 + MediaQuery.of(context).padding.bottom) : EdgeInsets.zero,
                      child: ChatGlass(
                      radius: 24,
                      refraction: true,
                      tint: _headerTint(resolvedWallpaper),
                      original: (child) => Container(
                        width: double.infinity,
                        padding: EdgeInsets.fromLTRB(20, 14, 20, 14 + MediaQuery.of(context).padding.bottom),
                        decoration: BoxDecoration(color: Tx.surface1, border: Border(top: BorderSide(color: Tx.border))),
                        child: child,
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: SizedBox(
                      width: double.infinity,
                      child: Row(children: [
                        Icon(CupertinoIcons.lock_fill, size: 16, color: Tx.subtle),
                        const SizedBox(width: 10),
                        Expanded(child: Text(blocked, style: Tx.body(13.5, color: Tx.onGlassMuted))),
                        if (c?.blockedByMe ?? false)
                          TextButton(onPressed: _unblock, child: Text(tr('Desbloquear'), style: Tx.body(14, weight: FontWeight.w600, color: Tx.accent))),
                      ]),
                      ),
                      ),
                    )
                  else ...[
                    if (isIx && !_selecting && !_typing && !_recording && _voicePath == null && _messages.isNotEmpty) _IxQuickPrompts(onSelect: _sendIxPrompt),
                    if (!isIx && !_selecting && _pet != null && _pet!.showPet && _pet!.attentionTips.isNotEmpty && !_petTipsDismissed)
                      PetAttentionTipsBar(
                        tips: _pet!.attentionTips,
                        highlight: _pet!.needsAttentionToday,
                        onOpen: _openPetPanel,
                        onDismiss: () {
                          setState(() => _petTipsDismissed = true);
                          unawaited(SharedPreferences.getInstance().then((p) => p.setBool(_petTipsDismissedKey, true)));
                        },
                      ),
                    if (!_selecting && c != null && c.spam)
                      Container(
                        margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                        decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(Tx.radiusMd), border: Border.all(color: Tx.border)),
                        child: Row(children: [
                          Icon(CupertinoIcons.exclamationmark_shield, size: 18, color: Tx.warning),
                          const SizedBox(width: 10),
                          Expanded(child: Text(tr('Este chat está en Spam.'), style: Tx.body(13, color: Tx.muted))),
                          TextButton(
                            onPressed: () => _notSpam(c),
                            child: Text(tr('No es spam'), style: Tx.body(13.5, weight: FontWeight.w600, color: Tx.accent)),
                          ),
                        ]),
                      ),
                    if (_selecting) _selectionBar() else _composer(busyWallpaper: ChatWallpaper.usesLightForeground(resolvedWallpaper)),
                  ],
                ],
              ),
            ),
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
      );
      }),
      ),
    );
  }

  double _dockHeight = 64;
  double _messageBottomInset = 0;

  /// Con vidrio líquido la barra de escribir flota sobre la conversación.
  Widget _dockLayout({required bool floating, required Widget body, required List<Widget> dock}) {
    if (!Appearance.instance.liquidGlass) {
      return Column(children: [Expanded(child: body), ...dock]);
    }
    final controls = _MeasureHeight(
      onHeight: (h) {
        if (mounted && (h - _dockHeight).abs() > .5) setState(() => _dockHeight = h);
      },
      child: LiquidGlassGroup(child: Column(mainAxisSize: MainAxisSize.min, children: dock)),
    );
    // La misma estructura siempre, para que el campo no pierda el foco.
    return LayoutBuilder(
      builder: (context, box) => Stack(fit: StackFit.expand, children: [
        Column(children: [
          Expanded(child: body),
          if (!floating) SizedBox(height: _dockHeight.clamp(0.0, box.maxHeight).toDouble()),
        ]),
        Positioned(left: 0, right: 0, bottom: 0, child: controls),
      ]),
    );
  }

  Widget _pinnedBanner(List<Message> pinned) {
    final index = _pinIndex % pinned.length;
    final p = pinned[index];
    return Padding(
      padding: Appearance.instance.liquidGlass ? const EdgeInsets.fromLTRB(8, 4, 8, 4) : EdgeInsets.zero,
      child: ChatGlass(
        radius: 18,
        refraction: true,
        tint: _headerTint(ChatWallpaper.resolve(_conversation?.wallpaper)),
        child: Material(
      color: Appearance.instance.liquidGlass ? Colors.transparent : Tx.surface1,
      borderRadius: Appearance.instance.liquidGlass ? BorderRadius.circular(18) : BorderRadius.zero,
      clipBehavior: Appearance.instance.liquidGlass ? Clip.antiAlias : Clip.none,
      child: InkWell(
        onTap: () {
          _jumpTo(p.id);
          if (pinned.length > 1) setState(() => _pinIndex = index + 1);
        },
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
          decoration: Appearance.instance.liquidGlass ? null : BoxDecoration(border: Border(bottom: BorderSide(color: Tx.border))),
          child: Row(children: [
            Container(width: 3, height: 32, decoration: BoxDecoration(gradient: _palette.gradient, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(
                  '${_isGroup ? tr('Mensaje destacado') : tr('Mensaje fijado')}${pinned.length > 1 ? ' ${tr('{n} de {total}', {
                          'n': index + 1,
                          'total': pinned.length
                        })}' : ''}',
                  style: Tx.body(12, weight: FontWeight.w700, color: _palette.accent),
                ),
                Text(p.summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13.5, color: Tx.text)),
              ]),
            ),
            IconButton(onPressed: _pinnedList, tooltip: tr('Ver todos'), icon: Icon(CupertinoIcons.pin, color: Tx.muted, size: 20)),
          ]),
        ),
      ),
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

  double _messageTopInset = 0;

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
            if (c?.e2ee ?? false) ...[
              const SizedBox(height: 10),
              EncryptedChatNotice(group: _isGroup, onTap: _openSecurityCode),
            ] else if (e2ee.ready) ...[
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
    final showThinking = _othersTyping.isNotEmpty || _othersRecording.isNotEmpty || (isIx && _ixAwaitingReply);
    final onWallpaper = ChatWallpaper.usesLightForeground(ChatWallpaper.resolve(_conversation?.wallpaper));
    final seen = _seenMap();
    final palette = _palette;
    final showE2eeTop = _older == null && (_conversation?.e2ee ?? false);
    // Lista invertida y ajustada a su contenido: con pocos mensajes la conversación empieza arriba (aviso de
    // cifrado, fecha y mensajes seguidos, como WhatsApp iOS); con muchos ocupa todo y el último queda abajo.
    final list = CustomScrollView(
      controller: _scroll,
      reverse: true,
      shrinkWrap: true,
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(10, showE2eeTop ? 2 : 10, 10, 14 + _messageBottomInset),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              addAutomaticKeepAlives: false,
              childCount: _messages.length + _pending.length + (_older != null ? 1 : 0) + (showThinking ? 1 : 0),
              (context, row) => _messageRow(row, showThinking: showThinking, isIx: isIx, onWallpaper: onWallpaper, seen: seen, palette: palette),
            ),
          ),
        ),
        if (showE2eeTop)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Center(child: EncryptedChatNotice(group: _isGroup, onTap: _openSecurityCode)),
            ),
          ),
        if (_messageTopInset > 0) SliverToBoxAdapter(child: SizedBox(height: _messageTopInset)),
      ],
    );
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Stack(children: [
        Positioned.fill(child: Align(alignment: Alignment.topCenter, child: list)),
        Positioned(
          right: 12,
          bottom: 12 + _messageBottomInset,
          child: ValueListenableBuilder<bool>(
            valueListenable: _showJumpDown,
            builder: (context, show, _) => _JumpDownButton(visible: show, onTap: _jumpToLatest),
          ),
        ),
      ]),
    );
  }

  Widget _messageRow(
    int row, {
    required bool showThinking,
    required bool isIx,
    required bool onWallpaper,
    required Map<int, List<User>> seen,
    required ChatPalette palette,
  }) {
          {
          if (showThinking && row == 0) {
            return isIx
                ? const _IxThinkingBubble()
                : _TypingBubble(
                    label: _isGroup ? _typingText() : null,
                    users: _isGroup && _othersRecording.isEmpty ? _typingUsers : const [],
                  );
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
          final metaOnWallpaper = onWallpaper ? (Tx.isDark ? Colors.white.withAlpha(215) : const Color(0xFFE9EDEF)) : Tx.subtle;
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
                  SystemNote(
                    text: m.systemText ?? '',
                    onWallpaper: onWallpaper,
                    code: m.systemCode,
                    group: _isGroup,
                    onEncryptedTap: _openSecurityCode,
                  )
                else
                  _withSelection(m, SwipeToReply(
                    enabled: !m.deleted && _canWrite && !_selecting,
                    onReply: () => _reply(m),
                    child: ChatBubbleEntrance(
                      animate: _bubbleEntrance.remove(m.id),
                      mine: m.isMine,
                      child: ChatBubble(
                        message: m,
                        palette: palette,
                        first: first,
                        last: last,
                        showTime: true,
                        onWallpaper: onWallpaper,
                        timeColor: metaOnWallpaper,
                        highlight: _highlight == m.id,
                        showName: _isGroup && first,
                        senderRole: _isGroup && m.sender != null ? _conversation?.group?.roleOf(m.sender!.id) : null,
                        allowSave: _canShareOut,
                        bubbleStyle: _conversation?.bubbleStyle ?? 'classic',
                        linkPreview: _linkPreviewFor(m),
                        onVideo: _openVideo,
                        avatarSlot: _isGroup || isIx,
                        ticks: !isIx,
                        read: _isGroup ? (seenBy != null && seenBy.isNotEmpty) : (_user != null && m.id <= _seenId),
                        showAvatar: last && (isIx || m.sender != null || !_isGroup),
                        isIx: isIx,
                        replyName: (r) => r.isMine ? tr('Tú') : (_isGroup ? r.senderName : _partnerName),
                        onAvatarTap: m.sender != null ? () => openProfile(context, m.sender!.username) : null,
                        onLongPress: () => _messageMenu(m),
                        onDoubleTap: m.deleted || m.viewOnce != null || !_allows('reactions') ? null : () => _react(m, _options.reactions.isEmpty ? '❤️' : _options.reactions.first),
                        onReplyTap: m.reply != null && m.reply!.available ? () => _jumpTo(m.reply!.id) : null,
                        onLocationTap: () {
                          final loc = m.location ?? MessageLocation.maybe(m.payload?.location);
                          if (loc != null) _openLocation(loc);
                        },
                        onViewOnce: () => _openViewOnce(m),
                        onUnlock: m.encrypted && !e2ee.ready ? _unlock : null,
                        onPollVote: _canWrite ? _votePoll : null,
                        onReactions: m.id > 0 && !_selecting
                            ? () => showReactionsSheet(
                                  context,
                                  m,
                                  onRemoveMine: m.myReaction != null ? () => _react(m, m.myReaction!) : null,
                                )
                            : null,
                      ),
                    ),
                  )),
                if (!isIx && _isGroup && seenBy != null && seenBy.isNotEmpty)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(padding: const EdgeInsets.only(top: 3, right: 8), child: SeenAvatars(users: seenBy, size: 15)),
                  ),
              ]),
            ),
          );
    }
  }

  Widget _composer({required bool busyWallpaper}) {
    final gif = _gif;
    final reply = _replyTo;
    final state = context.read<AppState>();
    final isIx = _isIxChat;
    final accent = isIx ? Tx.accent : _palette.accent;
    return Padding(
      padding: Appearance.instance.liquidGlass ? EdgeInsets.fromLTRB(8, 4, 8, 6 + (MediaQuery.of(context).viewInsets.bottom > 0 ? 0 : MediaQuery.of(context).padding.bottom)) : EdgeInsets.zero,
      child: ChatGlass(
        radius: 26,
        refraction: true,
        tint: _headerTint(ChatWallpaper.resolve(_conversation?.wallpaper)) ?? Tx.alpha(Tx.isDark ? TxDark.surface1 : Colors.white, .28),
        original: (child) => ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Tx.isDark ? const Color(0xD9161619) : const Color(0xE6F6F6F6),
                border: Border(top: BorderSide(color: Tx.isDark ? Colors.white.withAlpha(20) : Colors.black.withAlpha(30), width: .5)),
              ),
              child: child,
            ),
          ),
        ),
          child: Container(
            color: Colors.transparent,
            padding: Appearance.instance.liquidGlass
                ? const EdgeInsets.fromLTRB(4, 6, 4, 6)
                : EdgeInsets.fromLTRB(8, 8, 8, 8 + (MediaQuery.of(context).viewInsets.bottom > 0 ? 0 : MediaQuery.of(context).padding.bottom)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (reply != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(8, 0, 4, 6),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(reply.isMine ? tr('Respondiéndote a ti') : tr('Respondiendo a {name}', {'name': _nameOf(reply)}),
                            style: Tx.body(12.5, weight: FontWeight.w700)),
                        Text(reply.summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13, color: Tx.onGlassMuted)),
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
                  ] else
                    _ComposerIcon(icon: CupertinoIcons.plus, color: accent, busy: _locating, onTap: _attachMenu, size: 27),
                  const SizedBox(width: 2),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      constraints: const BoxConstraints(minHeight: 38),
                      decoration: BoxDecoration(
                        color: Appearance.instance.liquidGlass ? Tx.alpha(Colors.white, Appearance.instance.highContrast ? (Tx.isDark ? .06 : .35) : (Tx.isDark ? .03 : .12)) : (Tx.isDark ? const Color(0xFF232328) : Colors.white),
                        borderRadius: BorderRadius.circular(19),
                        border: Border.all(
                          width: .8,
                          color: _focus.hasFocus
                              ? accent.withAlpha(isIx ? 140 : 110)
                              : (isIx ? Tx.alpha(Tx.accent, .22) : (busyWallpaper && !Tx.isDark ? Colors.black.withAlpha(22) : Tx.borderStrong.withAlpha(150))),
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
                            inputFormatters: [
                              TrevixEmojiInputFormatter(
                                onStripped: () {
                                  if (mounted) toast(context, tr('Solo puedes usar emojis del teclado TREVIX.'));
                                },
                              ),
                            ],
                            decoration: InputDecoration(
                              hintText: isIx ? tr('Pregúntale a IX…') : tr('Mensaje'),
                              hintStyle: Tx.body(15.5, color: Appearance.instance.liquidGlass ? Tx.onGlassMuted : Tx.subtle),
                              counterText: '',
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.fromLTRB(14, 9, 4, 9),
                            ),
                          ),
                        ),
                        if (!isIx)
                          GestureDetector(
                            onTap: _pickEmoji,
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(4, 7, 10, 7),
                              child: Icon(CupertinoIcons.smiley, color: accent, size: 23),
                            ),
                          ),
                      ]),
                    ),
                  ),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _input,
                    builder: (_, value, __) {
                      final hasContent = value.text.trim().isNotEmpty || _gif != null;
                      final canRecord = !isIx && state.feature('voice_notes') && _allows('voice');
                      final canCamera = !isIx && (_allows('photos') || _allows('videos'));
                      final showSend = hasContent || !canRecord;
                      return AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.centerLeft,
                        child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: SizeTransition(sizeFactor: anim, axis: Axis.horizontal, child: child),
                            ),
                            child: hasContent || !canCamera || (!canRecord && _allows('voice'))
                                ? const SizedBox(key: ValueKey('no-cam'), width: 6)
                                : Padding(
                                    key: const ValueKey('cam'),
                                    padding: const EdgeInsets.only(left: 2),
                                    child: _ComposerIcon(icon: CupertinoIcons.camera, color: accent, onTap: _openLibrary, size: 25),
                                  ),
                          ),
                          _SendOrMicButton(
                            send: showSend,
                            enabled: hasContent,
                            gradient: isIx ? Tx.brand : _palette.gradient,
                            glow: isIx ? Tx.brandColors.core : accent,
                            accent: accent,
                            sendIcon: isIx ? CupertinoIcons.arrow_up : CupertinoIcons.paperplane_fill,
                            onSend: _send,
                            onMic: _startRecording,
                          ),
                        ]),
                      );
                    },
                  ),
                ]),
              ],
            ]),
          ),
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
        IconButton(onPressed: _cancelVoice, tooltip: tr('Descartar nota de voz'), icon: const Icon(CupertinoIcons.trash, color: Tx.danger)),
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
            onTap: () {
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
        GestureDetector(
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

/// Círculo con flecha hacia abajo (como WhatsApp iOS) que aparece al subir en la conversación.
class _JumpDownButton extends StatelessWidget {
  const _JumpDownButton({required this.visible, required this.onTap});

  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedScale(
        scale: visible ? 1 : (Appearance.instance.liquidGlass ? .4 : .6),
        duration: Appearance.motionReduced(context) ? Duration.zero : const Duration(milliseconds: 260),
        curve: visible ? (Appearance.instance.liquidGlass ? const LiquidSpringCurve() : Curves.easeOutBack) : Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: GestureDetector(
            onTap: onTap,
            child: ChatGlass(
              radius: 20,
              refraction: true,
              tint: Tx.alpha(Tx.isDark ? TxDark.surface1 : Colors.white, .45),
              original: (child) => ClipOval(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Tx.isDark ? const Color(0xCC232328) : const Color(0xE6FFFFFF),
                      border: Border.all(color: Tx.border),
                    ),
                    child: child,
                  ),
                ),
              ),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(CupertinoIcons.chevron_down, size: 18, color: Tx.text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón final del composer (estilo WhatsApp iOS): micrófono suelto cuando no hay texto y círculo de enviar cuando lo hay.
class _SendOrMicButton extends StatefulWidget {
  const _SendOrMicButton({
    required this.send,
    required this.enabled,
    required this.gradient,
    required this.glow,
    required this.accent,
    required this.sendIcon,
    required this.onSend,
    required this.onMic,
  });

  final bool send;
  final bool enabled;
  final Gradient gradient;
  final Color glow;
  final Color accent;
  final IconData sendIcon;
  final VoidCallback onSend;
  final VoidCallback onMic;

  @override
  State<_SendOrMicButton> createState() => _SendOrMicButtonState();
}

class _SendOrMicButtonState extends State<_SendOrMicButton> with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 120));

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _tap() {
    if (widget.send) {
      if (!widget.enabled) return;
      HapticFeedback.lightImpact();
      widget.onSend();
    } else {
      HapticFeedback.mediumImpact();
      widget.onMic();
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled;
    final Widget face = widget.send
        ? AnimatedContainer(
            key: const ValueKey('send'),
            duration: const Duration(milliseconds: 200),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: active ? widget.gradient : null,
              color: active ? null : Tx.surface3,
              shape: BoxShape.circle,
              boxShadow: active ? [BoxShadow(color: widget.glow.withAlpha(70), blurRadius: 8, offset: const Offset(0, 2))] : null,
            ),
            child: Icon(widget.sendIcon, color: active ? Colors.white : Tx.subtle, size: 17),
          )
        : SizedBox(
            key: const ValueKey('mic'),
            width: 36,
            height: 36,
            child: Icon(CupertinoIcons.mic, color: widget.accent, size: 25),
          );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _press.forward(),
      onTapUp: (_) => _press.reverse(),
      onTapCancel: () => _press.reverse(),
      onTap: _tap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 1),
        child: AnimatedBuilder(
          animation: _press,
          builder: (_, child) => Transform.scale(scale: 1 - _press.value * .12, child: child),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutBack,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) => RotationTransition(
              turns: Tween(begin: -.1, end: 0.0).animate(anim),
              child: ScaleTransition(scale: anim, child: FadeTransition(opacity: anim, child: child)),
            ),
            child: face,
          ),
        ),
      ),
    );
  }
}

class _ComposerIcon extends StatelessWidget {
  const _ComposerIcon({required this.icon, required this.color, required this.onTap, this.busy = false, this.size = 25});

  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool busy;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 36,
        height: 38,
        child: Center(child: busy ? const CupertinoActivityIndicator() : Icon(icon, color: color, size: size)),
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
  const _TypingBubble({this.label, this.users = const []});

  /// En los grupos, quién escribe.
  final String? label;

  /// En los grupos, fotos de quienes escriben a la izquierda de la burbuja (como en WhatsApp).
  final List<User> users;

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
    final users = widget.users.take(3).toList();
    final dots = ChatGlass(
      radius: 20,
      backdrop: false,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      original: (child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: Tx.isDark ? const Color(0xFF26262B) : const Color(0xFFEDEDF1), borderRadius: BorderRadius.circular(20)),
        child: child,
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            _dot(i),
          ],
        ]),
      ),
    );
    if (users.isNotEmpty) {
      const size = 28.0;
      const step = 14.0;
      return Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 2, top: 6, bottom: 2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (widget.label != null)
              Padding(
                padding: EdgeInsets.only(left: size + step * (users.length - 1) + 18, bottom: 3),
                child: Text(widget.label!, style: Tx.body(11.5, color: Tx.subtle)),
              ),
            Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: SizedBox(
                  width: size + step * (users.length - 1),
                  height: size,
                  child: Stack(children: [
                    for (var i = users.length - 1; i >= 0; i--)
                      Positioned(
                        left: step * i,
                        child: Container(
                          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Tx.bg, width: 1.5)),
                          child: Avatar(user: users[i], size: size - 3),
                        ),
                      ),
                  ]),
                ),
              ),
              const SizedBox(width: 6),
              dots,
            ]),
          ]),
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 36, top: 6, bottom: 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.label != null)
            Padding(padding: const EdgeInsets.only(left: 12, bottom: 3), child: Text(widget.label!, style: Tx.body(11.5, color: Tx.subtle))),
          ChatGlass(
            radius: 20,
            backdrop: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            original: (child) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: Tx.isDark ? const Color(0xFF26262B) : const Color(0xFFEDEDF1), borderRadius: BorderRadius.circular(20)),
              child: child,
            ),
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
      decoration: Appearance.instance.liquidGlass ? null : BoxDecoration(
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
            child: ChatGlass(
              radius: 16,
              tint: Tx.alpha(Tx.surface1, .6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              original: (child) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: Tx.surface2,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Tx.alpha(Tx.accent, .24)),
                ),
                child: child,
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
          ChatGlass(
            radius: 18,
            backdrop: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            original: (child) => Container(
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
              child: child,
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

/// Avisa de la altura de su contenido tras cada cambio de tamaño.
class _MeasureHeight extends StatefulWidget {
  const _MeasureHeight({required this.onHeight, required this.child});

  final ValueChanged<double> onHeight;
  final Widget child;

  @override
  State<_MeasureHeight> createState() => _MeasureHeightState();
}

class _MeasureHeightState extends State<_MeasureHeight> {
  void _report() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final size = context.size;
      if (size != null) widget.onHeight(size.height);
    });
  }

  @override
  void initState() {
    super.initState();
    _report();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _report();
          return true;
        },
        child: SizeChangedLayoutNotifier(child: widget.child),
      );
}
