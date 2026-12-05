import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

/// CSS para que el WebView de model-viewer no pinte un fondo blanco opaco
/// (en Android suele «filtrarse» fuera del ClipRRect).
const petModelViewerCss = '''
html, body {
  margin: 0;
  padding: 0;
  width: 100%;
  height: 100%;
  overflow: hidden;
  background-color: transparent !important;
}
model-viewer {
  width: 100%;
  height: 100%;
  background-color: transparent !important;
  --poster-color: transparent;
}
''';

ModelViewer buildPetModelViewer({
  required Key key,
  required String src,
  required String alt,
  bool autoRotate = true,
  bool cameraControls = false,
  bool autoPlay = false,
  String? animationName,
}) {
  return ModelViewer(
    key: key,
    src: src,
    alt: alt,
    autoRotate: autoRotate,
    cameraControls: cameraControls,
    disableZoom: !cameraControls,
    disablePan: !cameraControls,
    autoPlay: autoPlay,
    animationName: animationName,
    backgroundColor: const Color(0x00000000),
    interactionPrompt: InteractionPrompt.none,
    loading: Loading.eager,
    debugLogging: false,
    relatedCss: petModelViewerCss,
  );
}
