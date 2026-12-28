import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/appearance.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/media_gallery.dart';
import '../stories/story_collage.dart';

/// Resultado de la biblioteca: los archivos elegidos y si ya forman un collage.
class MediaLibraryResult {
  const MediaLibraryResult(this.items, {this.collage = false});
  final List<GalleryPick> items;
  final bool collage;
}

Future<MediaLibraryResult?> openMediaLibrary(
  BuildContext context, {
  int maxSelect = 10,
  bool photosOnly = false,
  bool videosOnly = false,
  bool allowCollage = true,
  bool gifsOnly = false,
  bool keepGifs = false,
  int? maxVideoSeconds,
  double collageAspect = .8,
  String? title,
}) {
  return Navigator.of(context).push<MediaLibraryResult>(
    CupertinoPageRoute(
      fullscreenDialog: true,
      builder: (_) => MediaLibraryScreen(
        maxSelect: maxSelect,
        photosOnly: photosOnly,
        videosOnly: videosOnly,
        allowCollage: allowCollage,
        gifsOnly: gifsOnly,
        keepGifs: keepGifs,
        maxVideoSeconds: maxVideoSeconds,
        collageAspect: collageAspect,
        title: title,
      ),
    ),
  );
}

/// Biblioteca común con fotos, videos, cámara y collage, como la de historias.
class MediaLibraryScreen extends StatelessWidget {
  const MediaLibraryScreen({
    super.key,
    this.maxSelect = 10,
    this.photosOnly = false,
    this.videosOnly = false,
    this.allowCollage = true,
    this.gifsOnly = false,
    this.keepGifs = false,
    this.maxVideoSeconds,
    this.collageAspect = .8,
    this.title,
  });

  final int maxSelect;
  final bool photosOnly;
  final bool videosOnly;
  final bool allowCollage;
  final bool gifsOnly;
  final bool keepGifs;
  final int? maxVideoSeconds;
  final double collageAspect;
  final String? title;

  Future<void> _capture(BuildContext context) async {
    Future<void> take(bool video) async {
      try {
        final picker = ImagePicker();
        final file = video
            ? await picker.pickVideo(
                source: ImageSource.camera,
                maxDuration: maxVideoSeconds == null ? null : Duration(seconds: maxVideoSeconds!),
              )
            : await picker.pickImage(source: ImageSource.camera, imageQuality: 90, maxWidth: 2560);
        if (file == null || !context.mounted) return;
        final seconds = video ? await VideoInfoReader.seconds(file.path) : null;
        if (!context.mounted) return;
        Navigator.pop(context, MediaLibraryResult([GalleryPick(path: file.path, isVideo: video, seconds: seconds)]));
      } catch (_) {
        if (context.mounted) toast(context, tr('No se pudo abrir la cámara. Revisa el permiso.'), error: true);
      }
    }

    if (photosOnly) return take(false);
    if (videosOnly) return take(true);
    actionSheet(context, [
      SheetAction(tr('Tomar foto'), CupertinoIcons.camera, () => take(false)),
      SheetAction(tr('Grabar video'), CupertinoIcons.videocam, () => take(true)),
    ], title: tr('Cámara'));
  }

  Future<void> _collage(BuildContext context) async {
    final path = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => StoryCollageScreen(initialAspect: collageAspect)),
    );
    if (path != null && context.mounted) {
      Navigator.pop(context, MediaLibraryResult([GalleryPick(path: path, isVideo: false)], collage: true));
    }
  }

  Widget _tile(IconData icon, String label, Gradient gradient, VoidCallback onTap) => GestureDetector(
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

  @override
  Widget build(BuildContext context) {
    final close = IconButton(
      tooltip: tr('Cerrar'),
      onPressed: () => Navigator.pop(context),
      icon: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 24),
    );
    return TxDark.scope(
      context,
      Scaffold(
        backgroundColor: TxDark.bg,
        body: SafeArea(
          bottom: false,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              child: Row(children: [
                if (Appearance.instance.liquidGlass)
                  LiquidGlassPane(borderRadius: BorderRadius.circular(22), child: close)
                else
                  close,
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title ?? tr('Añadir a tu publicación'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TxDark.display(21),
                  ),
                ),
              ]),
            ),
            Expanded(
              child: PhoneGallery(
                photosOnly: photosOnly || gifsOnly,
                videosOnly: videosOnly,
                gifsOnly: gifsOnly,
                keepGifs: keepGifs,
                maxVideoSeconds: maxVideoSeconds,
                maxSelect: videosOnly ? null : (maxSelect < 1 ? 1 : maxSelect),
                exclusiveVideos: !photosOnly && !videosOnly,
                onPick: (p) => Navigator.pop(context, MediaLibraryResult([p])),
                onPickMany: videosOnly ? null : (picks) => Navigator.pop(context, MediaLibraryResult(picks)),
                leading: [
                  if (!gifsOnly) _tile(CupertinoIcons.camera_fill, tr('Cámara'), Tx.brand, () => _capture(context)),
                  if (allowCollage && !videosOnly && !gifsOnly)
                    _tile(
                      CupertinoIcons.square_grid_2x2_fill,
                      tr('Collage'),
                      LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Tx.brandColors.secondary, Tx.brandColors.core],
                      ),
                      () => _collage(context),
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
