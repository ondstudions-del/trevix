import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'e2ee.dart';

/// Mensajes y cabecera de los chats ya cargados: en memoria y en el teléfono (un archivo por chat, como WhatsApp),
/// para abrirlos al instante y sin red. Los mensajes cifrados se guardan ya descifrados, dentro de la app.
class ChatCache {
  ChatCache._();

  static const _maxChats = 60;
  static const _maxDiskChats = 120;
  static const _maxDiskMessages = 400;
  static const _legacyKey = 'trevix_chats_disk_v1';
  static final _store = <int, ChatCacheEntry>{};
  static Directory? _dir;
  static final _writing = <int, Future<void>>{};

  static ChatCacheEntry? peek(int conversationId) => _store[conversationId];

  static Future<Directory> _folder() async {
    final cached = _dir;
    if (cached != null) return cached;
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/chat_store');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
      try {
        // La versión anterior guardaba todo junto en las preferencias.
        await (await SharedPreferences.getInstance()).remove(_legacyKey);
      } catch (_) {}
    }
    return _dir = dir;
  }

  static Future<File> _file(int conversationId) async => File('${(await _folder()).path}/$conversationId.json');

  /// Quita el chat de memoria y del teléfono (tras vaciar o eliminar la conversación).
  static Future<void> invalidate(int conversationId) async {
    _store.remove(conversationId);
    try {
      final f = await _file(conversationId);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Vacía varios chats a la vez (acción masiva de la bandeja).
  static Future<void> invalidateMany(Iterable<int> ids) async {
    for (final id in ids) {
      await invalidate(id);
    }
  }

  /// Borra todo lo guardado (al cerrar sesión o cambiar de cuenta).
  static Future<void> wipe() async {
    _store.clear();
    try {
      final dir = await _folder();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
    _dir = null;
  }

  /// Precarga el chat del teléfono antes de abrirlo (p. ej. al tocar la bandeja).
  static Future<void> prefetchDisk(int conversationId) async {
    if (peek(conversationId) != null) return;
    await loadDisk(conversationId);
  }

  static void _trimMemory() {
    while (_store.length >= _maxChats) {
      final oldest = _store.entries.reduce((a, b) => a.value.loadedAt.isBefore(b.value.loadedAt) ? a : b);
      _store.remove(oldest.key);
    }
  }

  /// Al salir del chat: memoria y teléfono con lo último (incluidos los mensajes que llegaron mientras estaba abierto).
  static void save({
    required int conversationId,
    required Conversation conversation,
    required List<Message> messages,
    required Map<String, dynamic>? older,
    required String since,
    required int seenId,
  }) {
    _trimMemory();
    final prev = _store[conversationId];
    _store[conversationId] = ChatCacheEntry(
      conversation: conversation,
      messages: List<Message>.from(messages),
      older: older == null ? null : Map<String, dynamic>.from(older),
      since: since,
      seenId: seenId,
      loadedAt: DateTime.now(),
      rawConversation: prev?.rawConversation,
    );
    final rawConversation = rawConversationOf(conversationId) ?? prev?.rawConversation;
    if (rawConversation == null) return;
    final raw = [for (final m in messages) if (m.id > 0 && m.raw != null && !m.expired) m.raw!];
    if (raw.isEmpty) return;
    _persist(conversationId, rawConversation, raw, older: older, since: since, seenId: seenId);
  }

  static Map<String, dynamic>? rawConversationOf(int conversationId) => _store[conversationId]?.rawConversation;

  /// Tras una carga del servidor: memoria y teléfono.
  static Future<void> saveFromApi({
    required int conversationId,
    required Map<String, dynamic> conversation,
    required List<Map<String, dynamic>> messages,
    required Map<String, dynamic>? older,
    required String since,
    required int seenId,
  }) async {
    final conv = Conversation.fromJson(conversation);
    final list = messages.map(Message.fromJson).where((m) => !m.expired).toList();
    for (final m in list) {
      final cipher = m.cipher?.ciphertext;
      final cached = e2ee.cached(m.id, cipher);
      if (m.payload == null && cached != null) m.payload = cached;
      if (m.payload != null) e2ee.remember(m.id, m.payload!.raw, cipher);
    }
    _trimMemory();
    _store[conversationId] = ChatCacheEntry(
      conversation: conv,
      messages: list,
      older: older == null ? null : Map<String, dynamic>.from(older),
      since: since,
      seenId: seenId,
      loadedAt: DateTime.now(),
      rawConversation: Map<String, dynamic>.from(conversation),
    );
    await _persist(conversationId, conversation, messages, older: older, since: since, seenId: seenId);
  }

  static Future<void> _persist(
    int conversationId,
    Map<String, dynamic> conversation,
    List<Map<String, dynamic>> messages, {
    required Map<String, dynamic>? older,
    required String since,
    required int seenId,
  }) {
    final slice = messages.length > _maxDiskMessages ? messages.sublist(messages.length - _maxDiskMessages) : messages;
    final plain = <String, dynamic>{};
    for (final m in slice) {
      final id = asInt(m['id']);
      if (id < 1 || m['e2ee'] is! Map) continue;
      final sealed = m['e2ee'] as Map;
      final opened = sealed['opened'];
      final p = e2ee.cached(id, asStr(sealed['ciphertext']));
      if (p != null) {
        plain['$id'] = p.raw;
      } else if (opened is Map) {
        plain['$id'] = Map<String, dynamic>.from(opened);
      }
    }
    final block = {
      'conversation': conversation,
      'messages': slice,
      if (plain.isNotEmpty) 'plain': plain,
      if (older != null) 'older': older,
      'since': since,
      'seen_id': seenId,
    };
    // Una escritura por chat a la vez; la última gana.
    final job = (_writing[conversationId] ?? Future<void>.value()).then((_) async {
      try {
        final f = await _file(conversationId);
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(jsonEncode(block), flush: true);
        await tmp.rename(f.path);
        await _trimDisk();
      } catch (_) {}
    });
    _writing[conversationId] = job;
    return job.whenComplete(() {
      if (identical(_writing[conversationId], job)) _writing.remove(conversationId);
    });
  }

  static Future<void> _trimDisk() async {
    final dir = await _folder();
    final files = <File>[
      await for (final e in dir.list())
        if (e is File && e.path.endsWith('.json')) e,
    ];
    if (files.length <= _maxDiskChats) return;
    final stamped = [for (final f in files) (f, await f.lastModified())]..sort((a, b) => a.$2.compareTo(b.$2));
    for (final (f, _) in stamped.take(files.length - _maxDiskChats)) {
      try {
        await f.delete();
      } catch (_) {}
    }
  }

  static Future<ChatCacheEntry?> loadDisk(int conversationId) async {
    final mem = peek(conversationId);
    if (mem != null) return mem;
    try {
      final f = await _file(conversationId);
      if (!await f.exists()) return null;
      final root = jsonDecode(await f.readAsString());
      if (root is! Map) return null;
      final j = Map<String, dynamic>.from(root);
      final rawConversation = Map<String, dynamic>.from(asMap(j['conversation']));
      final conv = Conversation.fromJson(rawConversation);
      final plain = j['plain'] is Map ? Map<String, dynamic>.from(j['plain'] as Map) : const <String, dynamic>{};
      final msgs = <Message>[];
      for (final e in j['messages'] is List ? j['messages'] as List : const []) {
        if (e is! Map) continue;
        final m = Message.fromJson(Map<String, dynamic>.from(e));
        if (m.expired) continue;
        final p = plain['${m.id}'];
        final cipher = m.cipher?.ciphertext;
        if (p is Map && m.payload == null) {
          final raw = Map<String, dynamic>.from(p);
          m.payload = e2ee.cached(m.id, cipher) ?? E2eePayload(raw);
          e2ee.remember(m.id, m.payload!.raw, cipher);
        } else if (m.payload != null) {
          e2ee.remember(m.id, m.payload!.raw, cipher);
        }
        msgs.add(m);
      }
      if (msgs.isEmpty) return null;
      final entry = ChatCacheEntry(
        conversation: conv,
        messages: msgs,
        older: j['older'] is Map ? Map<String, dynamic>.from(asMap(j['older'])) : null,
        since: asStr(j['since']),
        seenId: asInt(j['seen_id'], conv.partnerLastReadId),
        loadedAt: DateTime.now(),
        rawConversation: rawConversation,
      );
      _store[conversationId] = entry;
      return entry;
    } catch (_) {
      return null;
    }
  }

  static void patchConversation(int id, Conversation conversation) {
    final e = _store[id];
    if (e == null) return;
    e.conversation = conversation;
    e.loadedAt = DateTime.now();
  }
}

class ChatCacheEntry {
  ChatCacheEntry({
    required this.conversation,
    required this.messages,
    required this.older,
    required this.since,
    required this.seenId,
    required this.loadedAt,
    this.rawConversation,
  });

  Conversation conversation;
  final List<Message> messages;
  Map<String, dynamic>? older;
  String since;
  int seenId;
  DateTime loadedAt;
  final Map<String, dynamic>? rawConversation;
}
