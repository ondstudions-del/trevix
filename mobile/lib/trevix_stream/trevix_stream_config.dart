import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../core/session.dart';
import '../models/models.dart';

/// Trevix Stream — producto unificado (live, voz, OBS, llamadas).
class TrevixStreamConfig {
  TrevixStreamConfig({
    required this.realtimeUrl,
    required this.camera,
    required this.voiceChat,
    required this.obs,
    required this.audioCall,
    required this.videoCall,
  });

  final String realtimeUrl;
  final bool camera;
  final bool voiceChat;
  final bool obs;
  final bool audioCall;
  final bool videoCall;

  bool get ready => realtimeUrl.isNotEmpty;

  static TrevixStreamConfig? fromAppConfig(Json config) {
    final raw = asMap(asMap(config['features'])['trevix_stream']);
    if (raw.isEmpty) return fromLegacyLiveKit(config);
    final url = asStr(raw['realtime_url']);
    if (url.isEmpty) return fromLegacyLiveKit(config);
    final modes = asMap(raw['modes']);
    return TrevixStreamConfig(
      realtimeUrl: url,
      camera: modes.containsKey('camera') ? asBool(modes['camera']) : true,
      voiceChat: modes.containsKey('voice_chat') ? asBool(modes['voice_chat']) : true,
      obs: modes.containsKey('obs') ? asBool(modes['obs']) : true,
      audioCall: modes.containsKey('audio_call') ? asBool(modes['audio_call']) : true,
      videoCall: modes.containsKey('video_call') ? asBool(modes['video_call']) : false,
    );
  }

  static TrevixStreamConfig? fromLegacyLiveKit(Json config) {
    final raw = asMap(asMap(config['features'])['livekit']);
    final url = asStr(raw['url']);
    if (url.isEmpty) return null;
    return TrevixStreamConfig(
      realtimeUrl: url,
      camera: raw.containsKey('live') ? asBool(raw['live']) : true,
      voiceChat: raw.containsKey('live') ? asBool(raw['live']) : true,
      obs: raw.containsKey('live') ? asBool(raw['live']) : true,
      audioCall: raw.containsKey('audio_calls') ? asBool(raw['audio_calls']) : true,
      videoCall: raw.containsKey('video_calls') ? asBool(raw['video_calls']) : false,
    );
  }

  static TrevixStreamConfig? of(BuildContext context) =>
      fromAppConfig(context.read<AppState>().config);
}