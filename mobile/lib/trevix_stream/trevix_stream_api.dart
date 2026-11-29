import '../core/livekit_api.dart';

export '../core/livekit_api.dart';

typedef StreamSession = LiveKitSession;
typedef StreamJoin = LiveKitJoin;

Future<LiveObsCredentials> streamPrepareObs() => liveKitPrepareObs();

Future<LiveKitJoin> streamStartLiveJoin({
  String? title,
  String? description,
  String? hashtags,
  String? category,
  String? coverUrl,
  String liveMode = 'camera',
  bool isAdult = false,
}) =>
    liveKitStartLiveJoin(
      title: title,
      description: description,
      hashtags: hashtags,
      category: category,
      coverUrl: coverUrl,
      liveMode: liveMode,
      isAdult: isAdult,
    );