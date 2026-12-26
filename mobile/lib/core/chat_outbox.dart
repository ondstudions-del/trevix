import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import 'chat_sender.dart';

/// Cola durable de mensajes pendientes (texto y rutas locales) para reenviar al volver online.
class ChatOutbox {
  ChatOutbox._();

  static const _key = 'trevix_chat_outbox_v1';
  static const _max = 40;

  static Future<List<OutboxItem>> all() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list.whereType<Map>().map((e) => OutboxItem.fromJson(Map<String, dynamic>.from(e))).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(List<OutboxItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = items.length > _max ? items.sublist(items.length - _max) : items;
    await prefs.setString(_key, jsonEncode(trimmed.map((e) => e.toJson()).toList()));
  }

  static Future<void> enqueue(OutboxItem item) async {
    final items = await all();
    items.removeWhere((e) => e.clientId == item.clientId);
    items.add(item);
    await _write(items);
  }

  static Future<void> remove(int clientId) async {
    final items = await all();
    items.removeWhere((e) => e.clientId == clientId);
    await _write(items);
  }

  static Future<List<OutboxItem>> forConversation(int conversationId) async {
    return (await all()).where((e) => e.conversationId == conversationId || (conversationId == 0 && e.conversationId == 0)).toList();
  }
}

class OutboxItem {
  OutboxItem({
    required this.clientId,
    required this.conversationId,
    this.toUsername,
    this.chatEncrypted = false,
    required this.myId,
    required this.createdAtMs,
    required this.out,
  });

  factory OutboxItem.fromJson(Map<String, dynamic> j) => OutboxItem(
        clientId: asInt(j['client_id']),
        conversationId: asInt(j['conversation_id']),
        toUsername: asStrOrNull(j['to']),
        chatEncrypted: asBool(j['e2ee']),
        myId: asInt(j['my_id']),
        createdAtMs: asInt(j['created_at_ms']),
        out: Outgoing(
          text: asStr(j['text']),
          imagePath: asStrOrNull(j['image_path']),
          videoPath: asStrOrNull(j['video_path']),
          videoSeconds: asInt(j['video_seconds']),
          videoWidth: asInt(j['video_width']),
          videoHeight: asInt(j['video_height']),
          posterPath: asStrOrNull(j['poster_path']),
          voicePath: asStrOrNull(j['voice_path']),
          voiceSeconds: asInt(j['voice_seconds']),
          voiceOnce: asBool(j['voice_once']),
          viewSeconds: asIntOrNull(j['view_seconds']),
          replyTo: asIntOrNull(j['reply_to']),
          gif: j['gif'] is Map ? Gif.maybe(j['gif']) : null,
        ),
      );

  final int clientId;
  final int conversationId;
  final String? toUsername;
  final bool chatEncrypted;
  final int myId;
  final int createdAtMs;
  final Outgoing out;

  Map<String, dynamic> toJson() => {
        'client_id': clientId,
        'conversation_id': conversationId,
        if (toUsername != null) 'to': toUsername,
        'e2ee': chatEncrypted,
        'my_id': myId,
        'created_at_ms': createdAtMs,
        'text': out.text,
        if (out.imagePath != null) 'image_path': out.imagePath,
        if (out.videoPath != null) 'video_path': out.videoPath,
        'video_seconds': out.videoSeconds,
        'video_width': out.videoWidth,
        'video_height': out.videoHeight,
        if (out.posterPath != null) 'poster_path': out.posterPath,
        if (out.voicePath != null) 'voice_path': out.voicePath,
        'voice_seconds': out.voiceSeconds,
        'voice_once': out.voiceOnce,
        if (out.viewSeconds != null) 'view_seconds': out.viewSeconds,
        if (out.replyTo != null) 'reply_to': out.replyTo,
        if (out.gif != null)
          'gif': {
            'id': out.gif!.id,
            'kind': out.gif!.kind,
            'url': out.gif!.url,
            'width': out.gif!.width,
            'height': out.gif!.height,
            'title': out.gif!.title,
          },
      };
}
