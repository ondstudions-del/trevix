import '../core/i18n.dart';

enum StreamMode { camera, voiceChat, obs }

extension StreamModeId on StreamMode {
  String get apiValue => switch (this) {
        StreamMode.camera => 'camera',
        StreamMode.voiceChat => 'voice_chat',
        StreamMode.obs => 'obs',
      };

  static StreamMode fromApi(String v) => switch (v) {
        'voice_chat' => StreamMode.voiceChat,
        'obs' => StreamMode.obs,
        _ => StreamMode.camera,
      };

  String get label => switch (this) {
        StreamMode.camera => tr('Cámara'),
        StreamMode.voiceChat => tr('Voz'),
        StreamMode.obs => tr('OBS'),
      };

  String get subtitle => switch (this) {
        StreamMode.camera => tr('Live con cámara del móvil'),
        StreamMode.voiceChat => tr('Sala de voz en vivo con invitados'),
        StreamMode.obs => tr('Retransmisión desde OBS Studio'),
      };
}