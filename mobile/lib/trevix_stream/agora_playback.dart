import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';

import '../core/livekit_api.dart';

/// Reproduce un live OBS vía Agora (canal del Media Gateway).
class AgoraObsPlayback extends StatefulWidget {
  const AgoraObsPlayback({super.key, required this.playback, this.fit = BoxFit.contain});

  final StreamAgoraPlayback playback;
  final BoxFit fit;

  @override
  State<AgoraObsPlayback> createState() => _AgoraObsPlaybackState();
}

class _AgoraObsPlaybackState extends State<AgoraObsPlayback> {
  RtcEngine? _engine;
  int? _remoteUid;
  String? _error;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final p = widget.playback;
    try {
      final engine = createAgoraRtcEngine();
      await engine.initialize(RtcEngineContext(appId: p.appId));
      await engine.setChannelProfile(ChannelProfileType.channelProfileLiveBroadcasting);
      await engine.setClientRole(role: ClientRoleType.clientRoleAudience);
      // Bocinas / media — no modo llamada (auricular).
      await engine.setAudioProfile(
        profile: AudioProfileType.audioProfileMusicHighQualityStereo,
        scenario: AudioScenarioType.audioScenarioGameStreaming,
      );
      await engine.setDefaultAudioRouteToSpeakerphone(true);
      engine.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (_, __) {
            if (mounted) setState(() => _ready = true);
          },
          onUserJoined: (_, remoteUid, __) {
            final hostUid = widget.playback.hostUid;
            if (hostUid > 0 && remoteUid != hostUid) return;
            if (mounted) setState(() => _remoteUid = remoteUid);
          },
          onUserOffline: (_, remoteUid, __) {
            if (mounted && _remoteUid == remoteUid) setState(() => _remoteUid = null);
          },
          onError: (err, msg) {
            if (mounted) setState(() => _error = '$err $msg');
          },
        ),
      );
      await engine.enableVideo();
      await engine.joinChannel(
        token: p.token,
        channelId: p.channel,
        uid: p.uid,
        options: const ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
          clientRoleType: ClientRoleType.clientRoleAudience,
          autoSubscribeVideo: true,
          autoSubscribeAudio: true,
        ),
      );
      if (!mounted) {
        await engine.leaveChannel();
        await engine.release();
        return;
      }
      setState(() => _engine = engine);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  void dispose() {
    final engine = _engine;
    _engine = null;
    unawaited(Future(() async {
      if (engine != null) {
        await engine.leaveChannel();
        await engine.release();
      }
    }));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(child: Text(_error!, style: const TextStyle(color: Colors.white70, fontSize: 13)));
    }
    final engine = _engine;
    final remote = _remoteUid;
    if (engine == null || remote == null) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }
    return AgoraVideoView(
      controller: VideoViewController.remote(
        rtcEngine: engine,
        canvas: VideoCanvas(uid: remote),
        connection: RtcConnection(channelId: widget.playback.channel),
      ),
    );
  }
}