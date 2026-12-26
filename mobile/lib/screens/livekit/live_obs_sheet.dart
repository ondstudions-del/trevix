import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../core/livekit_api.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'live_glass.dart';
import 'obs_copy_field.dart';

Future<void> showLiveObsSheet(BuildContext context, LiveObsCredentials creds) {
  if (!creds.valid) {
    toast(context, tr('No hay datos RTMP para OBS.'), error: true);
    return Future.value();
  }
  return showLiveGlassSheet(
    context,
    title: tr('Transmitir con OBS'),
    subtitle: tr('En OBS: Ajustes → Emisión → Servicio «Personalizado…». Luego inicia la transmisión.'),
    initialSize: 0.9,
    footer: SoftButton(label: tr('Listo'), expand: true, height: 48, onPressed: () => Navigator.pop(context)),
    children: [
      ObsCopyField(label: tr('Servidor'), value: creds.rtmpUrl),
      const SizedBox(height: 12),
      ObsCopyField(label: tr('Clave de retransmisión'), value: creds.streamKey, secret: true),
      if (creds.hasOverlayComments) ...[
        const SizedBox(height: 12),
        ObsCopyField(label: tr('URL comentarios (OBS)'), value: creds.overlayCommentsUrl!),
      ],
      if (creds.hasOverlayGifts) ...[
        const SizedBox(height: 12),
        ObsCopyField(label: tr('URL regalos (OBS)'), value: creds.overlayGiftsUrl!),
      ],
      const SizedBox(height: 14),
      _ObsTipCard(
        title: tr('Ajustes de video (para que no se trabe)'),
        body: tr(
          'Lienzo y salida 1280×720 (16:9), 30 fps. Control de tasa CBR, bitrate 2500–2800 kbps, fotograma clave cada 2 s. Codificador x264 «veryfast» o NVENC; B-frames en 0. No uses 1080p ni bitrates altos: el servidor lo reescala a 720p y se corta el movimiento.',
        ),
      ),
      const SizedBox(height: 10),
      _ObsTipCard(
        title: tr('Fuente «Navegador» en OBS'),
        body: tr(
          '1280×720, fondo transparente. El vídeo y el audio del live solo entran por RTMP desde OBS.',
        ),
      ),
    ],
  );
}

class _ObsTipCard extends StatelessWidget {
  const _ObsTipCard({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Tx.surface3,
        borderRadius: BorderRadius.circular(Tx.radiusMd),
        border: Border.all(color: Tx.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Tx.body(13, weight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(body, style: Tx.body(12.5, color: Tx.muted, height: 1.4)),
          ],
        ),
      ),
    );
  }
}
