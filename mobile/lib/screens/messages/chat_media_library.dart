import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../core/appearance.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/media_gallery.dart';
import '../stories/story_collage.dart';
/// Biblioteca de TREVIX para el chat (como en historias): fotos y videos del teléfono, cámara y grabar video.
/// Devuelve el [GalleryPick] elegido.
class ChatMediaLibrary extends StatelessWidget {
  const ChatMediaLibrary({super.key, this.recipient = ''});

  final String recipient;

  Future<void> _capture(BuildContext context, {required bool video}) async {
    XFile? file;
    try {
      file = video
          ? await ImagePicker().pickVideo(source: ImageSource.camera)
          : await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 90, maxWidth: 2000);
    } catch (_) {
      if (context.mounted) toast(context, tr('No se pudo abrir la cámara. Revisa el permiso.'), error: true);
      return;
    }
    if (file == null || !context.mounted) return;
    Navigator.pop(context, GalleryPick(path: file.path, isVideo: video));
  }

  Future<void> _collage(BuildContext context) async {
    final path = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const StoryCollageScreen(initialAspect: 1)),
    );
    if (path != null && context.mounted) Navigator.pop(context, GalleryPick(path: path, isVideo: false));
  }

  Widget _tile({required IconData icon, required String label, required Gradient gradient, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(gradient: gradient),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: Colors.white, size: 30),
          const SizedBox(height: 8),
          Text(label, style: TxDark.body(13.5, weight: FontWeight.w700)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return TxDark.scope(
      context,
      Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          bottom: false,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 10, 6),
              child: Row(children: [
                Builder(builder: (context) {
                  final close = IconButton(
                    tooltip: tr('Cerrar'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 24),
                  );
                  return Appearance.instance.liquidGlass
                      ? LiquidGlassPane(borderRadius: BorderRadius.circular(22), child: close)
                      : close;
                }),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  recipient.isEmpty ? tr('Enviar foto o video') : tr('Enviar a {name}', {'name': recipient}),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TxDark.display(22),
                ),
              ),
            ),
            Expanded(
              child: PhoneGallery(
                onPick: (p) => Navigator.pop(context, p),
                leading: [
                  _tile(
                    icon: CupertinoIcons.camera_fill,
                    label: tr('Cámara'),
                    gradient: Tx.brand,
                    onTap: () => _capture(context, video: false),
                  ),
                  _tile(
                    icon: CupertinoIcons.videocam_fill,
                    label: tr('Grabar video'),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Tx.brandColors.secondary, Tx.brandColors.core],
                    ),
                    onTap: () => _capture(context, video: true),
                  ),
                  _tile(
                    icon: CupertinoIcons.square_grid_2x2_fill,
                    label: tr('Collage'),
                    gradient: Tx.brand,
                    onTap: () => _collage(context),
                  ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
