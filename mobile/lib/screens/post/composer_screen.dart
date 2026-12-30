import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail_platform_interface.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../app.dart' show navigatorKey;
import '../../core/api.dart';
import '../../core/audio.dart';
import '../../core/catalog.dart';
import '../../core/device.dart';
import '../../core/drafts.dart';
import '../../core/events.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/twemoji.dart';
import '../../core/xmas.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/event_card.dart';
import '../../widgets/format_bar.dart';
import '../../widgets/upload_progress.dart';
import '../../core/video_tools.dart';
import '../../core/live_gif.dart';
import '../../core/post_image_edit.dart';
import 'post_image_editor.dart';
import '../../widgets/gif_picker.dart';
import '../../widgets/media.dart';
import '../../widgets/mention_field.dart';
import '../../widgets/rich_body.dart';
import '../../widgets/song_chip.dart';
import '../../widgets/styled_body_controller.dart';
import '../../widgets/group_invite_card.dart';
import '../../widgets/link_preview.dart';
import '../../widgets/youtube_card.dart';
import '../../widgets/story_layers.dart' show filtered;
import '../music/music_picker.dart';
import '../playlists/playlist_screens.dart';
import '../reels/reel_draft.dart';
import '../xmas/xmas_create_screen.dart';
import '../xmas/xmas_tree_screen.dart';
import 'event_form_screen.dart';
import 'scheduled_posts.dart';
import '../editor/media_library_screen.dart';
import '../../widgets/media_gallery.dart';
import '../stories/story_collage.dart';
import '../../core/appearance.dart';
import '../../widgets/emoji_text.dart';

const _lifeEventsFallback = {
  'job': 'Nuevo trabajo',
  'graduation': 'Graduación',
  'move': 'Mudanza a una nueva ciudad',
  'relationship': 'Nueva relación',
  'family': 'Nuevo miembro en la familia',
  'travel': 'Viaje',
  'achievement': 'Logro personal',
  'project': 'Nuevo proyecto',
  'birthday': 'Cumpleaños',
  'other': 'Acontecimiento importante',
};

/// Crear (publicación o hilo), editar o compartir. Devuelve la publicación resultante al cerrar.
class ComposerScreen extends StatefulWidget {
  const ComposerScreen({
    super.key,
    this.edit,
    this.share,
    this.community,
    this.format = 'post',
    this.song,
    this.startWithEvent = false,
    this.startWithVideo = false,
    this.reel,
    this.draft,
    this.sharedImages = const [],
    this.sharedText,
  });

  final Post? edit;
  final Post? share;
  final Community? community;
  final String format;
  final Song? song;

  /// Abre directamente el formulario del evento (botón «Crear evento» de la sección Eventos).
  final bool startWithEvent;
  /// Abre directamente la elección del video (botón «Reel» del menú Crear y Reels).
  final bool startWithVideo;
  /// Reel que viene de la cámara de reels (video, miniatura, filtro y canción sincronizada).
  final ReelDraft? reel;

  /// Borrador guardado en el teléfono que se retoma (se borra al publicarlo).
  final Draft? draft;

  /// Fotos y texto (o enlace) que llegan compartidos desde otra app.
  final List<String> sharedImages;
  final String? sharedText;

  @override
  State<ComposerScreen> createState() => _ComposerScreenState();
}

class _ComposerScreenState extends State<ComposerScreen> {
  late final StyledBodyController _body = StyledBodyController(markdown: widget.edit?.body ?? '');
  late String _format = widget.edit?.format ?? widget.format;
  late String _visibility = widget.edit?.visibility ?? 'public';
  late Community? _community = widget.community;
  final List<XFile> _images = [];
  /// Versiones y dirección de cada imagen, por la ruta que se muestra ahora.
  final Map<String, PostImageEdit> _imageEdits = {};
  /// Medios ya publicados al editar (se pueden quitar; solo se permiten añadir fotos nuevas).
  late final List<Media> _existingMedia = List<Media>.from(widget.edit?.media ?? const []);
  final Set<int> _removedMediaIds = {};
  XFile? _video;
  /// Miniatura del video (primer segundo), generada en el teléfono y subida junto al video.
  String? _poster;
  int? _videoSeconds;
  bool _preparingVideo = false;
  bool _preparingGif = false;
  PickedSong? _song;
  bool _songRemoved = false;
  /// Filtro del reel y si el video va sin sonido propio, con la canción a su compás.
  String? _reelFilter;
  bool _songSync = false;
  bool _busy = false;
  String? _error;
  final FocusNode _focus = FocusNode();
  String? _background;
  String? _lifeEvent;
  PostPlace? _place;
  Gif? _gif;
  EventDraft? _event;
  bool _locating = false;

  /// Encuesta: el texto es la pregunta y estas son las respuestas (de 2 a 4). null = sin encuesta.
  List<TextEditingController>? _poll;
  int _pollDays = 1;
  static const _pollMax = 4;
  static const _pollDurations = [1, 3, 7];

  /// Marca del autor: contenido para adultos, oculto a menores de edad.
  bool _showBackgrounds = false;
  bool _adult = false;
  bool _spoiler = false;
  bool _temporary = false;

  /// Hora en que el servidor publicará sola esta publicación. null = se publica ahora.
  DateTime? _scheduledAt;

  /// Producto en comunidad de ventas (datos del listing).
  static const _productCategories = [
    'Electrónica', 'Moda', 'Hogar', 'Vehículos', 'Inmuebles', 'Servicios',
    'Alimentos', 'Belleza', 'Deportes', 'Otros',
  ];
  final _listingTitle = EmojiEditingController();
  final _listingDescription = EmojiEditingController();
  final _listingPrice = TextEditingController();
  final _listingContact = TextEditingController();
  String _listingCategory = _productCategories.last;
  String _listingContactType = 'message';

  /// Listas de reproducción a las que se agregará el reel al publicar (creadores).
  Set<int> _playlistIds = {};

  bool get _editing => widget.edit != null;
  bool get _sharing => widget.share != null;
  int get _maxFiles => context.read<AppState>().limit('max_files_per_post', 10);
  List<Media> get _keptMedia => _existingMedia.where((m) => m.id == null || !_removedMediaIds.contains(m.id)).toList();
  bool get _hasExistingVideo => _keptMedia.any((m) => m.isVideo);
  bool get _hasFiles => _images.isNotEmpty || _video != null || _keptMedia.isNotEmpty;
  int get _mediaSlotsUsed => _keptMedia.length + _images.length + (_video != null ? 1 : 0);

  bool get _hasVisualMedia => _hasFiles || _gif != null;

  bool get _salesCommunity {
    final c = _community ?? widget.community;
    return !_editing && !_sharing && (c?.isSales ?? false);
  }

  bool get _canPlaylist {
    final me = context.read<AppState>().me?.user;
    return !_editing && !_sharing && me?.isCreator == true;
  }

  /// Motivo por el que no se pueden adjuntar fotos o videos ahora mismo (o null si se puede).
  String? get _filesBlocked {
    if (_poll != null) return tr('Una encuesta se publica solo con su pregunta. Quita la encuesta primero.');
    if (_gif != null) return tr('Un sticker se publica sin fotos ni videos. Quita el sticker primero.');
    if (_event != null) return tr('Un evento solo lleva su portada. Quita el evento primero.');
    if (_background != null) return tr('Una publicación con fondo de color no lleva fotos ni videos.');
    return null;
  }

  Map<String, String> get _lifeEvents {
    final fromServer = asMap(context.read<AppState>().config['life_events']);
    return fromServer.isEmpty ? _lifeEventsFallback : {for (final e in fromServer.entries) e.key: asStr(e.value)};
  }

  /// Para que el botón «Atrás» del sistema pregunte si guardar el borrador en cuanto hay texto.
  bool _bodyEmpty = true;

  @override
  void initState() {
    super.initState();
    final song = widget.edit?.song ?? widget.song;
    if (song != null && song.available) _song = PickedSong(song, song.clipStart ?? 0);
    final reel = widget.reel;
    final draft = widget.draft;
    if (draft != null && !_editing && !_sharing) {
      _restore(draft);
    } else if (reel != null && !_editing && !_sharing) {
      _format = 'post';
      _video = XFile(reel.path);
      _poster = reel.poster;
      _videoSeconds = reel.seconds?.round();
      _reelFilter = reel.filter;
      if (reel.song != null) _song = reel.song;
      _songSync = reel.songSync && reel.song != null;
    } else if ((widget.sharedImages.isNotEmpty || widget.sharedText != null) && !_editing && !_sharing) {
      _format = 'post';
      _images.addAll(widget.sharedImages.take(_maxFiles).map(XFile.new));
      if (widget.sharedText != null) _body.loadMarkdown(widget.sharedText!);
    } else if (widget.startWithEvent && !_editing && !_sharing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _editEvent();
      });
    } else if (widget.startWithVideo && !_editing && !_sharing) {
      _format = 'post';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openLibrary(videosOnly: true);
      });
    }
    if (_noThreads && _format == 'thread' && !_editing) _format = 'post';
    _background = widget.edit?.background;
    if (!_canTextBackground) _background = null;
    _bodyEmpty = _body.text.trim().isEmpty;
    _body.addListener(() {
      final empty = _body.text.trim().isEmpty;
      final linked = LinkPreviewCard.firstUrl(_body.text) != null || YouTubeCard.extractId(_body.text) != null;
      if (linked && _background != null) _background = null;
      if ((empty != _bodyEmpty || linked) && mounted) setState(() => _bodyEmpty = empty);
    });
  }

  bool get _isThread => _format == 'thread';

  bool get _canTextBackground =>
      !_editing &&
      !_sharing &&
      !_hasFiles &&
      _gif == null &&
      _event == null &&
      _poll == null &&
      _song == null &&
      _lifeEvent == null &&
      LinkPreviewCard.firstUrl(_body.text) == null &&
      YouTubeCard.extractId(_body.text) == null;

  /// Las cuentas de creador de contenido no publican hilos (el servidor también lo rechaza).
  bool get _noThreads => context.read<AppState>().me?.user.isCreator ?? false;

  late String? _draftId = widget.draft?.id;

  void _restore(Draft d) {
    final data = d.data;
    _format = asStr(data['format'], 'post');
    _body.loadMarkdown(asStr(data['body']));
    _visibility = asStr(data['visibility'], 'public');
    _background = asStrOrNull(data['background']);
    _lifeEvent = asStrOrNull(data['life_event']);
    _place = PostPlace.maybe(data['place']);
    _reelFilter = asStrOrNull(data['filter']);
    _videoSeconds = asIntOrNull(data['seconds']);
    for (var i = 0; d.files.containsKey('image$i'); i++) {
      _images.add(XFile(d.files['image$i']!));
    }
    final video = d.files['video'];
    if (video != null) _video = XFile(video);
    _poster = d.files['poster'];
    draftSong(data).then((picked) {
      if (!mounted) return;
      if (picked == null) {
        if (asInt(data['song_id']) > 0) toast(context, tr('La canción del borrador ya no está disponible.'), error: true);
        return;
      }
      setState(() {
        _song = PickedSong(picked.$1, picked.$2);
        _songSync = asBool(data['song_sync']) && _video != null;
      });
    });
  }

  bool get _hasContent =>
      !_bodyEmpty || _hasFiles || _song != null || _place != null || _lifeEvent != null || _gif != null || _event != null || _poll != null;

  /// Guarda lo escrito y los archivos en el teléfono (Perfil › Borradores). El GIF, el evento y la comunidad no se guardan.
  Future<bool> _saveDraft() async {
    final me = context.read<AppState>().me;
    if (me == null) return false;
    final song = _song;
    try {
      _draftId = await drafts.save(
        id: _draftId,
        kind: _video != null ? 'reel' : 'post',
        userId: me.user.id,
        data: {
          'format': _format,
          'body': _body.toMarkdown(),
          'visibility': _visibility,
          if (_background != null) 'background': _background,
          if (_lifeEvent != null) 'life_event': _lifeEvent,
          if (_place != null) 'place': {'name': _place!.name, 'lat': _place!.lat, 'lng': _place!.lng},
          if (_reelFilter != null) 'filter': _reelFilter,
          if (_videoSeconds != null) 'seconds': _videoSeconds,
          if (song != null) ...{'song_id': song.song.id, 'song_start': song.start, 'song_sync': _songSync},
        },
        files: {
          for (var i = 0; i < _images.length; i++) 'image$i': _images[i].path,
          if (_video != null) 'video': _video!.path,
          if (_poster != null) 'poster': _poster!,
        },
      );
      if (mounted) toast(context, tr('Guardado en Borradores (en tu perfil).'));
      return true;
    } catch (_) {
      if (mounted) toast(context, tr('No se pudo guardar el borrador. Revisa el espacio libre del teléfono.'), error: true);
      return false;
    }
  }

  Future<void> _cancel() async {
    if (_editing || _sharing || !_hasContent || _busy) {
      Navigator.pop(context);
      return;
    }
    final choice = await showCupertinoModalPopup<String>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(tr('¿Guardar como borrador?')),
        message: Text(tr('Los borradores se guardan solo en este teléfono, en tu perfil › Borradores.')),
        actions: [
          CupertinoActionSheetAction(onPressed: () => Navigator.pop(ctx, 'save'), child: Text(tr('Guardar borrador'))),
          CupertinoActionSheetAction(isDestructiveAction: true, onPressed: () => Navigator.pop(ctx, 'discard'), child: Text(_draftId != null ? tr('Salir sin guardar los cambios') : tr('Descartar'))),
        ],
        cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(ctx), child: Text(tr('Seguir editando'))),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'save' && !await _saveDraft()) return;
    if (mounted) Navigator.pop(context);
  }

  /// Los hilos solo llevan texto e imágenes: al elegir «Hilo» se quita lo que no admite.
  void _setFormat(String format) {
    if (format == _format) return;
    if (format == 'thread') {
      final dropped = _video != null || _gif != null || (_song != null && !_songRemoved) || _place != null || _lifeEvent != null || _event != null || _poll != null;
      if (dropped) songPlayer.stop('composer');
      _disposePoll();
      setState(() {
        _format = 'thread';
        _video = null;
        _poster = null;
        _videoSeconds = null;
        _reelFilter = null;
        _songSync = false;
        _gif = null;
        _song = null;
        _place = null;
        _lifeEvent = null;
        _event = null;
      });
      if (dropped) toast(context, tr('Los hilos solo llevan texto e imágenes: quitamos lo demás.'));
    } else {
      setState(() => _format = 'post');
    }
  }

  @override
  void dispose() {
    _listingTitle.dispose();
    _listingDescription.dispose();
    _listingPrice.dispose();
    _listingContact.dispose();
    _body.dispose();
    _focus.dispose();
    _disposePoll();
    songPlayer.stop('composer');
    super.dispose();
  }

  void _disposePoll() {
    for (final c in _poll ?? const <TextEditingController>[]) {
      c.dispose();
    }
    _poll = null;
  }

  /// Una encuesta va solo con su pregunta (el servidor también lo exige).
  bool _blockByPoll() {
    if (_poll == null) return false;
    toast(context, tr('Una encuesta se publica solo con su pregunta. Quita la encuesta primero.'), error: true);
    return true;
  }

  /// «Crear publicación de REGALOS DE NAVIDAD»: cambia el compositor por el del árbol (con el texto ya escrito).
  void _openXmas() {
    final season = XmasApi.cachedSeason;
    if (season?.myTreeId != null) {
      Navigator.of(context).pop();
      openXmasTree(navigatorKey.currentContext ?? context);
      return;
    }
    Navigator.of(context).pushReplacement(CupertinoPageRoute<void>(builder: (_) => XmasCreateScreen(initialMessage: _body.text.trim())));
  }

  void _togglePoll() {
    if (_poll != null) {
      setState(_disposePoll);
      return;
    }
    if (_hasFiles || _song != null || _gif != null || _event != null || _lifeEvent != null) {
      toast(context, tr('Una encuesta se publica solo con su pregunta: quita las fotos, el video, la música, el GIF, el evento o el acontecimiento.'), error: true);
      return;
    }
    setState(() {
      _poll = [EmojiEditingController(), EmojiEditingController()];
      _pollDays = 1;
      _format = 'post';
      _background = null;
    });
    _focus.requestFocus();
  }

  bool _blockFiles() {
    final reason = _filesBlocked;
    if (reason != null) toast(context, reason, error: true);
    return reason != null;
  }

  Future<void> _chooseSticker() async {
    if (_blockByPoll()) return;
    if (_hasFiles) {
      toast(context, tr('Un sticker se publica sin fotos ni videos. Quítalos primero.'), error: true);
      return;
    }
    final gif = await pickGif(context, kind: 'sticker', stickersOnly: true);
    if (gif != null && mounted) {
      setState(() {
        _gif = gif;
        _event = null;
        _background = null;
      });
    }
  }

  Future<void> _chooseGif() async {
    if (_preparingGif || _blockByPoll()) return;
    if (_gif != null) {
      toast(context, tr('Un sticker se publica sin fotos ni videos. Quita el sticker primero.'), error: true);
      return;
    }
    if (_video != null || _hasExistingVideo) {
      toast(context, tr('Un GIF no se publica junto a un video.'), error: true);
      return;
    }
    if (_blockFiles()) return;
    final remaining = _maxFiles - _mediaSlotsUsed;
    if (remaining <= 0) {
      toast(context, tr('Puedes adjuntar hasta {max} archivos.', {'max': _maxFiles}), error: true);
      return;
    }
    final result = await openMediaLibrary(
      context,
      maxSelect: remaining,
      photosOnly: true,
      allowCollage: false,
      gifsOnly: true,
      title: tr('Elige un GIF'),
    );
    if (result == null || result.items.isEmpty || !mounted) return;
    final gifs = result.items.where((e) => e.path.toLowerCase().endsWith('.gif')).toList();
    if (gifs.isEmpty) {
      toast(context, tr('Elige un GIF de la galería.'), error: true);
      return;
    }
    setState(() {
      _event = null;
      _background = null;
    });
    await _addPicks(gifs);
  }

  Future<void> _chooseLocation() async {
    if (_salesCommunity) {
      await _useCurrentPlace();
      return;
    }
    actionSheet(context, [
      SheetAction(tr('Usar mi ubicación actual'), CupertinoIcons.location_fill, _useCurrentPlace),
      SheetAction(tr('Escribir un lugar'), CupertinoIcons.pencil, () async {
        final name = await prompt(context, tr('¿Dónde estás?'), hint: tr('Ej.: Parque Simón Bolívar, Bogotá'), action: tr('Añadir'), maxLength: 120);
        final clean = name?.trim() ?? '';
        if (clean.isNotEmpty && mounted) setState(() => _place = PostPlace(name: clean));
      }),
      if (_place != null) SheetAction(tr('Quitar ubicación'), CupertinoIcons.trash, () => setState(() => _place = null), destructive: true),
    ], title: tr('Ubicación'));
  }

  Future<void> _useCurrentPlace() async {
    setState(() => _locating = true);
    try {
      final place = await DeviceAccess.currentPlace();
      if (mounted) setState(() => _place = PostPlace(name: place.name, lat: place.lat, lng: place.lng));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _locating = false);
  }

  void _chooseLifeEvent() {
    if (_blockByPoll()) return;
    actionSheet(context, [
      for (final e in _lifeEvents.entries) SheetAction(tr(e.value), lifeEventIcon(e.key), () => setState(() => _lifeEvent = e.key)),
      if (_lifeEvent != null) SheetAction(tr('Quitar acontecimiento'), CupertinoIcons.trash, () => setState(() => _lifeEvent = null), destructive: true),
    ], title: tr('Acontecimiento importante'));
  }

  Future<void> _editEvent() async {
    if (_blockByPoll()) return;
    if (_hasFiles || _gif != null) {
      toast(context, tr('Un evento solo lleva su portada: quita las fotos, el video o el GIF.'), error: true);
      return;
    }
    final draft = await Navigator.of(context).push<EventDraft>(
      CupertinoPageRoute(fullscreenDialog: true, builder: (_) => EventFormScreen(initial: _event)),
    );
    if (draft != null && mounted) {
      setState(() {
        _event = draft;
        _format = 'post';
        _background = null;
      });
    }
  }

  void _insertMention() {
    final v = _body.value;
    final start = v.selection.isValid ? v.selection.start : v.text.length;
    final end = v.selection.isValid ? v.selection.end : v.text.length;
    final insert = start > 0 && v.text[start - 1].trim().isNotEmpty ? ' @' : '@';
    _body.value = TextEditingValue(
      text: v.text.replaceRange(start, end, insert),
      selection: TextSelection.collapsed(offset: start + insert.length),
    );
    _focus.requestFocus();
  }

  bool get _videosAllowed => !_salesCommunity && !_isThread && !_editing;

  /// Una sola biblioteca para fotos, cámara, videos y collage.
  Future<void> _openLibrary({bool videosOnly = false}) async {
    FocusScope.of(context).unfocus();
    if (_preparingVideo || _preparingGif) return;
    if (_video != null) {
      await _previewVideo(_video!.path);
      return;
    }
    if (_blockFiles()) return;
    if (_hasExistingVideo) {
      toast(context, tr('Una publicación con video no admite más archivos.'), error: true);
      return;
    }
    final remaining = _maxFiles - _mediaSlotsUsed;
    if (remaining <= 0) {
      toast(context, tr('Puedes adjuntar hasta {max} archivos.', {'max': _maxFiles}), error: true);
      return;
    }
    final app = context.read<AppState>();
    final photosOnly = !_videosAllowed || _mediaSlotsUsed > 0;
    final result = await openMediaLibrary(
      context,
      maxSelect: remaining,
      photosOnly: photosOnly && !videosOnly,
      videosOnly: videosOnly,
      allowCollage: !videosOnly,
      keepGifs: true,
      maxVideoSeconds: app.limit('video_max_seconds', 300),
    );
    if (result == null || result.items.isEmpty || !mounted) return;
    await _addPicks(result.items);
  }

  /// Adjunta lo elegido en la galería. El editor de contenido no se abre en las publicaciones.
  Future<void> _addPicks(List<GalleryPick> items) async {
    if (items.isEmpty || !mounted) return;
    final maxSeconds = context.read<AppState>().limit('video_max_seconds', 300);
    final videos = items.where((e) => e.isVideo).toList();
    if (videos.isNotEmpty) {
      final video = videos.first;
      if (video.seconds != null && video.seconds! > maxSeconds + .5) {
        toast(context, tr('El video puede durar como mucho {length}.', {'length': clockText(maxSeconds)}), error: true);
        return;
      }
      await _setVideoPath(video.path, seconds: video.seconds);
      return;
    }
    final maxImage = context.read<AppState>().limit('image_max_bytes', 8 * 1024 * 1024);
    final fitting = <GalleryPick>[];
    for (final e in items) {
      if (e.path.toLowerCase().endsWith('.gif') && await File(e.path).length() > maxImage) continue;
      fitting.add(e);
    }
    if (!mounted) return;
    if (fitting.length < items.length) {
      toast(context, tr('El GIF puede pesar como mucho {mb} MB.', {'mb': '${maxImage ~/ (1024 * 1024)}'}), error: true);
    }
    items = fitting;
    if (items.isEmpty) return;
    if (!items.any((e) => e.livePath != null)) {
      setState(() => _images.addAll(items.map((e) => XFile(e.path))));
      return;
    }
    // Las fotos live se publican como GIF animado.
    setState(() => _preparingGif = true);
    final paths = <String>[];
    try {
      for (final e in items) {
        final live = e.livePath;
        final gif = live == null ? null : await LiveGif.fromClip(live, maxBytes: maxImage);
        if (gif != null) _imageEdits[gif] = PostImageEdit(still: e.path, gif: gif);
        paths.add(gif ?? e.path);
      }
    } finally {
      if (mounted) {
        setState(() {
          _preparingGif = false;
          _images.addAll(paths.map(XFile.new));
        });
      }
    }
  }

  Future<void> _editImage(XFile image) async {
    if (_busy || _preparingGif) return;
    FocusScope.of(context).unfocus();
    final edit = _imageEdits[image.path] ?? PostImageEdit.fromPath(image.path);
    final result = await push<PostImageResult>(
      context,
      PostImageEditor(edit: edit, maxBytes: context.read<AppState>().limit('image_max_bytes', 8 * 1024 * 1024)),
      fullscreen: true,
    );
    if (result == null || !mounted) return;
    final i = _images.indexOf(image);
    if (i < 0) return;
    setState(() {
      _imageEdits.remove(image.path);
      _imageEdits[result.path] = result.edit;
      _images[i] = XFile(result.path);
    });
  }

  Future<void> _setVideoPath(String path, {String? poster, double? seconds, int? maxBytes}) async {
    final limit = maxBytes ?? context.read<AppState>().limit('video_max_bytes', 300 * 1024 * 1024);
    setState(() => _preparingVideo = true);
    try {
      final size = await File(path).length();
      if (size > limit) {
        if (mounted) {
          toast(context, tr('El video pesa {size} MB y el máximo es {max} MB. Recórtalo o grábalo en menor calidad.', {'size': (size / 1048576).round(), 'max': (limit / 1048576).round()}), error: true);
        }
        return;
      }
      final length = seconds ?? await _videoLength(path);
      final cover = poster ?? await _makePoster(path, length);
      if (!mounted) return;
      setState(() {
        _video = XFile(path);
        _poster = cover;
        _videoSeconds = length?.round();
      });
    } finally {
      if (mounted) setState(() => _preparingVideo = false);
    }
  }

  Future<void> _collageFromImages() async {
    if (_images.length < 2) return;
    final path = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => StoryCollageScreen(initialAspect: .8, initialPhotos: [for (final i in _images.take(6)) i.path])),
    );
    if (path == null || !mounted) return;
    setState(() {
      final rest = _images.skip(6).toList();
      _images
        ..clear()
        ..add(XFile(path))
        ..addAll(rest);
    });
  }

  /// Duración del video en segundos (null si el teléfono no puede leerla; el servidor la vuelve a comprobar).
  Future<void> _previewVideo(String path) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withAlpha(235),
      builder: (_) => _VideoPreviewDialog(path: path),
    );
  }

  Future<double?> _videoLength(String path) async {
    final c = VideoPlayerController.file(File(path));
    try {
      await c.initialize();
      final ms = c.value.duration.inMilliseconds;
      return ms > 0 ? ms / 1000 : null;
    } catch (_) {
      return null;
    } finally {
      await c.dispose();
    }
  }

  /// Fotograma del primer segundo (o antes si el video es muy corto) como miniatura del reel.
  Future<String?> _makePoster(String path, double? seconds) async {
    try {
      final dir = await getTemporaryDirectory();
      final dest = '${dir.path}/poster_${DateTime.now().microsecondsSinceEpoch}.jpg';
      final atMs = seconds == null ? 0 : min(1000, (seconds * 1000 / 3).round());
      final ok = await FcNativeVideoThumbnail().saveThumbnailToFile(
        srcFile: path,
        destFile: dest,
        width: 1080,
        height: 1080,
        quality: 82,
        at: FcVideoThumbnailTime(atMs, FcVideoThumbnailTimeUnit.milliseconds),
      );
      return ok && await File(dest).exists() ? dest : null;
    } catch (_) {
      return null;
    }
  }

  Map<String, String> _visibilities(Me me) =>
      visibilitiesFor(collaborator: me.collaboratorActive && !_sharing, current: widget.edit?.visibility);

  static IconData _visibilityIcon(String key) => switch (key) {
        'public' => CupertinoIcons.globe,
        'followers' => CupertinoIcons.person_2_fill,
        'subscribers' => CupertinoIcons.star_circle_fill,
        _ => CupertinoIcons.lock_fill,
      };

  Future<void> _chooseSong() async {
    if (_blockByPoll()) return;
    if (_songSync) {
      toast(context, tr('El reel se grabó al ritmo de esta canción. Quítala si quieres publicarlo con su propio sonido.'));
      return;
    }
    final picked = await pickSong(context, clipSeconds: context.read<AppState>().limit('song_clip_seconds', 30), current: _song);
    if (picked != null && mounted) {
      setState(() {
        _song = picked;
        _songRemoved = false;
      });
    }
  }

  Future<void> _choosePlaylists() async {
    if (_video == null) {
      toast(context, tr('Primero adjunta el video del reel para usar listas de reproducción.'));
      return;
    }
    final picked = await showComposerPlaylistPicker(context, selected: _playlistIds);
    if (picked != null && mounted) setState(() => _playlistIds = picked);
  }

  Future<void> _chooseCommunity() async {
    final picked = await showModalBottomSheet<Community?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CommunityPicker(),
    );
    if (picked != null && mounted) setState(() => _community = picked.id == 0 ? null : picked);
  }

  Map<String, String> _listingFields() {
    if (!_salesCommunity) return {};
    final price = double.tryParse(_listingPrice.text.trim().replaceAll(',', '.')) ?? 0;
    final place = _place;
    return {
      'listing[title]': _listingTitle.text.trim(),
      'listing[product_category]': _listingCategory,
      'listing[price]': '$price',
      'listing[contact_type]': _listingContactType,
      if (_listingContact.text.trim().isNotEmpty) 'listing[contact_value]': _listingContact.text.trim(),
      if (place != null && place.name.isNotEmpty) 'listing[location_name]': place.name,
      if (place?.lat != null) 'listing[location_lat]': '${place!.lat}',
      if (place?.lng != null) 'listing[location_lng]': '${place!.lng}',
    };
  }

  String _salesBodyText() => _listingDescription.text.trim().isNotEmpty ? _listingDescription.text.trim() : _listingTitle.text.trim();

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_salesCommunity) {
      final raw = _body.toMarkdown();
      final cleaned = TwemojiCatalog.sanitize(raw);
      if (cleaned != raw) {
        _body.loadMarkdown(cleaned);
        if (mounted) toast(context, tr('Solo puedes usar emojis del teclado TREVIX.'));
      }
    }
    final body = _salesCommunity ? _salesBodyText() : _body.toMarkdown().trim();
    final song = _song;
    if (_salesCommunity) {
      if (_images.isEmpty) {
        setState(() => _error = tr('Sube al menos una foto del producto.'));
        return;
      }
      if (_video != null) {
        setState(() => _error = tr('En ventas publica el producto con fotos, no con video.'));
        return;
      }
      if (_listingTitle.text.trim().isEmpty) {
        setState(() => _error = tr('Indica el título del producto.'));
        return;
      }
      if (_listingDescription.text.trim().isEmpty) {
        setState(() => _error = tr('Escribe la descripción del producto.'));
        return;
      }
      if (_place == null || _place!.lat == null || _place!.lng == null) {
        setState(() => _error = tr('Indica la ubicación precisa del producto (botón de ubicación).'));
        return;
      }
      final price = double.tryParse(_listingPrice.text.trim().replaceAll(',', '.')) ?? 0;
      if (price <= 0) {
        setState(() => _error = tr('Indica un precio mayor a cero.'));
        return;
      }
      if (_listingContactType == 'whatsapp' && _listingContact.text.trim().isEmpty) {
        setState(() => _error = tr('Indica un número de WhatsApp.'));
        return;
      }
      if (_listingContactType == 'phone' && _listingContact.text.trim().isEmpty) {
        setState(() => _error = tr('Indica un teléfono de contacto.'));
        return;
      }
    }
    if (!_sharing && !_salesCommunity && body.isEmpty && !_hasFiles && song == null && _gif == null && _event == null && _lifeEvent == null) {
      setState(() => _error = tr('Escribe algo, añade una foto, un video, un GIF, un sticker o elige una canción.'));
      return;
    }
    if (_format == 'thread' && body.isEmpty) {
      setState(() => _error = tr('Los hilos necesitan texto.'));
      return;
    }
    final poll = _sharing || _editing ? null : _poll?.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
    if (poll != null) {
      if (body.isEmpty) {
        setState(() => _error = tr('Escribe la pregunta de la encuesta.'));
        return;
      }
      if (poll.length < 2) {
        setState(() => _error = tr('La encuesta lleva de {min} a {max} respuestas.', {'min': 2, 'max': _pollMax}));
        return;
      }
      if (poll.map((t) => t.toLowerCase()).toSet().length != poll.length) {
        setState(() => _error = tr('Las respuestas de la encuesta no pueden repetirse.'));
        return;
      }
    }
    if (_preparingVideo) {
      setState(() => _error = tr('Espera un momento: estamos preparando el video.'));
      return;
    }
    if (_preparingGif) {
      setState(() => _error = tr('Espera un momento: estamos preparando el GIF.'));
      return;
    }
    if (!_sharing && !_editing && _adult && !_hasVisualMedia) {
      setState(() => _error = tr('El contenido +18 debe incluir al menos una foto o un video.'));
      return;
    }

    final scheduledAt = _scheduledAt;
    if (scheduledAt != null && scheduledAt.isBefore(DateTime.now().add(scheduleMinLead))) {
      setState(() => _error = tr('Programa la publicación para dentro de al menos 5 minutos.'));
      return;
    }

    // Editar / compartir: rápido y se espera en pantalla.
    if (_editing || _sharing) {
      await _submitBlocking(body: body, song: song, poll: poll);
      return;
    }

    // Nueva publicación: vuelve al Para ti al instante; la subida sigue con %.
    if (postUploadProgress.value != null) {
      setState(() => _error = tr('Espera a que termine de subirse tu otra publicación.'));
      return;
    }
    _publishInBackground(body: body, song: song, poll: poll);
  }

  Future<void> _submitBlocking({required String body, required PickedSong? song, required List<String>? poll}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ApiResponse res;
      if (_editing) {
        final original = widget.edit!.song;
        final removeIds = _removedMediaIds.toList();
        final fields = <String, String>{
          'body': body,
          if (widget.edit!.community == null) 'visibility': _visibility,
          if (_songRemoved) 'song_id': '0',
          if (song != null && song.song.id != original?.id) 'song_id': '${song.song.id}',
          if (song != null) 'song_start': '${song.start}',
          if (removeIds.isNotEmpty) 'remove_media_ids': removeIds.join(','),
        };
        if (_images.isNotEmpty || removeIds.isNotEmpty) {
          res = await api.upload(
            'posts/${widget.edit!.id}/edit',
            fields: fields,
            files: [
              for (var i = 0; i < _images.length; i++) Upload('media[$i]', _images[i].path, filename: _images[i].name),
            ],
          );
        } else {
          res = await api.patch('posts/${widget.edit!.id}', {
            'body': body,
            if (widget.edit!.community == null) 'visibility': _visibility,
            if (_songRemoved) 'song_id': 0,
            if (song != null && song.song.id != original?.id) 'song_id': song.song.id,
            if (song != null) 'song_start': song.start,
          });
        }
      } else {
        final fields = _uploadFields(body: body, song: song, poll: poll);
        final files = _postFiles();
        if (files.isEmpty) {
          res = await api.post('posts', {
            ...fields,
            if (_event != null) 'event': _event!.fields(),
            if (poll != null) 'poll_options': poll,
          });
        } else {
          res = await api.upload('posts', fields: {
            ...fields,
            if (_event != null)
              for (final e in _event!.fields().entries) 'event[${e.key}]': e.value,
          }, files: files);
        }
      }
      final post = Post.fromJson(res.map);
      if (!_editing) postCreated.value = post;
      if (!_editing && post.hasVideo && _playlistIds.isNotEmpty) {
        unawaited(addPostToPlaylists(post.id, _playlistIds));
      }
      final draftId = _draftId;
      if (draftId != null) unawaited(drafts.delete(draftId));
      if (!mounted) return;
      toast(context, _editing ? tr('Cambios guardados.') : tr('Compartiste la publicación.'));
      if (!_editing && post.hasVideo) {
        if (_playlistIds.isEmpty) {
          await offerPostPublishPlaylistPicker(context, post);
        }
      }
      if (!mounted) return;
      Navigator.pop(context, post);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.fields.isNotEmpty ? e.fields.values.join('\n') : e.message;
      });
    }
  }

  Map<String, String> _uploadFields({required String body, required PickedSong? song, required List<String>? poll}) {
    return {
      'body': body,
      'format': _sharing ? 'post' : _format,
      'visibility': _community != null ? 'public' : _visibility,
      if (_community != null) 'community_id': '${_community!.id}',
      if (_sharing) 'shared_post_id': '${widget.share!.id}',
      if (song != null && !_sharing) 'song_id': '${song.song.id}',
      if (song != null && !_sharing) 'song_start': '${song.start}',
      if (!_sharing) ...{
        if (_background != null && _canTextBackground) 'background': _background!,
        if (_lifeEvent != null) 'life_event': _lifeEvent!,
        if (_place != null) 'location_name': _place!.name,
        if (_place?.lat != null && _place?.lng != null) ...{'location_lat': '${_place!.lat}', 'location_lng': '${_place!.lng}'},
        if (_gif != null) ...{'gif_id': _gif!.id, 'gif_kind': _gif!.kind},
        if (_video != null && _reelFilter != null) 'filter': _reelFilter!,
        if (_video != null && _songSync && song != null) 'song_sync': '1',
        if (_adult) 'is_adult': '1',
        if (_spoiler) 'spoiler': '1',
        if (_temporary) 'temporary': '1',
        if (_scheduledAt != null) 'scheduled_at': scheduleValue(_scheduledAt!),
        if (poll != null) 'poll_days': '$_pollDays',
      },
      ..._listingFields(),
    };
  }

  List<Upload> _postFiles() {
    final cover = _event?.cover;
    return [
      for (var i = 0; i < _images.length; i++) Upload('media[$i]', _images[i].path, filename: _images[i].name),
      if (_video != null) Upload('media[0]', _video!.path, filename: _video!.name),
      if (_video != null && _poster != null) Upload('poster', _poster!, filename: 'poster.jpg'),
      if (cover != null) Upload('event_cover', cover.path, filename: cover.name),
    ];
  }

  /// Reel/cámara apilan varias pantallas; un solo pop deja el editor de video visible un instante.
  void _closeComposerForBackgroundPublish() {
    if (!mounted) return;
    if (widget.reel != null) {
      navigatorKey.currentState?.popUntil((route) => route.isFirst);
      return;
    }
    Navigator.pop(context);
  }

  /// Cierra el compositor, abre el Para ti y sube en segundo plano con porcentaje.
  void _publishInBackground({required String body, required PickedSong? song, required List<String>? poll}) {
    final fields = _uploadFields(body: body, song: song, poll: poll);
    final files = _postFiles();
    final eventFields = _event?.fields();
    final draftId = _draftId;
    final userId = context.read<AppState>().me?.user.id;
    final draftData = <String, dynamic>{
      'format': _format,
      'body': _body.toMarkdown(),
      'visibility': _visibility,
      if (_background != null) 'background': _background,
      if (_lifeEvent != null) 'life_event': _lifeEvent,
      if (_place != null) 'place': {'name': _place!.name, 'lat': _place!.lat, 'lng': _place!.lng},
      if (_reelFilter != null) 'filter': _reelFilter,
      if (song != null) ...{'song_id': song.song.id, 'song_start': song.start, 'song_sync': _songSync},
    };
    final draftFiles = <String, String>{
      for (var i = 0; i < _images.length; i++) 'image$i': _images[i].path,
      if (_video != null) 'video': _video!.path,
      if (_poster != null) 'poster': _poster!,
    };
    final draftKind = _video != null ? 'reel' : 'post';
    final playlistIds = Set<int>.from(_playlistIds);
    final scheduledAt = _scheduledAt;
    final videoPath = _video?.path;
    final thumbnail = _video != null
        ? _poster
        : (_images.isNotEmpty ? _images.first.path : _event?.cover?.path);

    postUploadProgress.value = files.isEmpty ? 0.15 : 0;
    final uploadId = postUpload.start(
      kind: _video != null ? UploadKind.reel : UploadKind.post,
      thumbnail: thumbnail,
      userId: userId,
    );
    if (videoPath != null && thumbnail == null) {
      unawaited(VideoTools.poster(videoPath, _videoSeconds?.toDouble(), side: 240)
          .then((p) => postUpload.setThumbnail(uploadId, p)));
    }
    homeTabRequest.value = 0;
    _closeComposerForBackgroundPublish();

    () async {
      var confirmed = false;
      Future<void> failed(String message) async {
        String? saved;
        if (userId != null) {
          try {
            saved = await drafts.save(id: draftId, kind: draftKind, userId: userId, data: draftData, files: draftFiles);
            message = '$message ${tr('La guardamos en Borradores (en tu perfil) para que la vuelvas a intentar.')}';
          } catch (_) {}
        }
        final savedId = saved;
        postUpload.fail(
          uploadId,
          message,
          openDraft: savedId == null || userId == null
              ? null
              : (_) async {
                  final list = await drafts.list(userId);
                  final ctx = navigatorKey.currentContext;
                  if (ctx == null || !ctx.mounted) return;
                  final found = list.where((d) => d.id == savedId);
                  if (found.isEmpty) {
                    toast(ctx, tr('Este borrador ya no está disponible.'), error: true);
                    return;
                  }
                  await push<Post>(ctx, ComposerScreen(draft: found.first), fullscreen: true);
                },
        );
      }

      try {
        final ApiResponse res;
        if (files.isEmpty) {
          postUploadProgress.value = 0.45;
          postUpload.finalizing(uploadId);
          res = await api.post('posts', {
            ...fields,
            if (eventFields != null) 'event': eventFields,
            if (poll != null) 'poll_options': poll,
          });
          postUploadProgress.value = 1;
        } else {
          postUpload.uploading(uploadId);
          res = await api.upload(
            'posts',
            fields: {
              ...fields,
              if (eventFields != null)
                for (final e in eventFields.entries) 'event[${e.key}]': e.value,
            },
            files: files,
            onProgress: (p) {
              postUploadProgress.value = p;
              postUpload.transfer(uploadId, p);
            },
          );
        }
        if (scheduledAt != null) {
          confirmed = true;
          if (draftId != null) {
            await preserveUploadThumbnail(postUpload, uploadId);
            unawaited(drafts.delete(draftId));
          }
          postUpload.success(uploadId);
          scheduledPostsChanged.value++;
          final overlay = navigatorKey.currentState?.overlay?.context;
          if (overlay != null && overlay.mounted) {
            toast(overlay, tr('Programada para {when}. La encuentras en Borradores.', {'when': scheduleLabel(scheduledAt)}));
          }
          return;
        }
        final post = Post.fromJson(res.map);
        confirmed = true;
        postCreated.value = post;
        if (draftId != null) {
          await preserveUploadThumbnail(postUpload, uploadId);
          unawaited(drafts.delete(draftId));
        }
        postUpload.success(uploadId);
        if (post.hasVideo && playlistIds.isNotEmpty) await addPostToPlaylists(post.id, playlistIds);
        if (post.hasVideo && playlistIds.isEmpty) {
          final overlay = navigatorKey.currentState?.overlay?.context;
          if (overlay != null && overlay.mounted) await offerPostPublishPlaylistPicker(overlay, post);
        }
      } on ApiException catch (e) {
        final message = e.fields.isNotEmpty ? e.fields.values.join('\n') : e.message;
        if (confirmed) {
          final overlay = navigatorKey.currentState?.overlay?.context;
          if (overlay != null && overlay.mounted) toast(overlay, message, error: true);
        } else {
          await failed(message);
        }
      } catch (_) {
        if (!confirmed) await failed(tr('No se pudo publicar. Revisa tu conexión.'));
      } finally {
        postUploadProgress.value = null;
      }
    }();
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().me!;
    final maxBody = context.read<AppState>().limit('post_body', 2000);
    final title = _editing
        ? tr('Editar')
        : _sharing
            ? tr('Compartir')
            : _salesCommunity
                ? tr('Publicar producto')
                : (_format == 'thread' ? tr('Nuevo hilo') : tr('Nueva publicación'));
    final canMedia = !_sharing && (!_editing || !_hasExistingVideo);
    final canSong = !_sharing;
    final canAddPhotos = canMedia && _video == null && !_hasExistingVideo;

    return PopScope(
      canPop: _editing || _sharing || _busy || !_hasContent,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: Scaffold(
      appBar: GlassBar(
        title: title,
        leading: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          onPressed: _cancel,
          child: Text(tr('Cancelar'), style: Tx.body(15.5, color: Tx.muted)),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GradientButton(
              label: _editing ? tr('Guardar') : (_scheduledAt != null ? tr('Programar') : tr('Publicar')),
              expand: false,
              height: 38,
              loading: _busy,
              onPressed: _submit,
            ),
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 30), children: [
            if (!_editing && !_sharing && !_noThreads && !_salesCommunity)
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Align(alignment: Alignment.centerLeft, child: _formatSelector()),
              ),
            if (!_editing && !_sharing && _isThread)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(tr('Los hilos llevan texto y, si quieres, imágenes.'), style: Tx.body(12.5, color: Tx.subtle)),
              ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Avatar(user: me.user, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  NameLine(user: me.user),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    if (!_salesCommunity && _community == null && widget.edit?.community == null)
                      _MiniSelect(
                        icon: _visibilityIcon(_visibility),
                        label: _visibilities(me)[_visibility] ?? _visibility,
                        onTap: () => actionSheet(context, [
                          for (final e in _visibilities(me).entries)
                            SheetAction(e.value, _visibilityIcon(e.key), () => setState(() => _visibility = e.key)),
                        ], title: tr('¿Quién puede verla?')),
                      ),
                    if (!_salesCommunity && !_editing && widget.community == null)
                      _MiniSelect(
                        icon: CupertinoIcons.person_3_fill,
                        label: _community?.name ?? tr('Mi perfil'),
                        onTap: _chooseCommunity,
                      ),
                    if (widget.community != null || _salesCommunity)
                      _MiniSelect(icon: CupertinoIcons.person_3_fill, label: (_community ?? widget.community)!.name),
                  ]),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            if (_salesCommunity) _salesListingForm(),
            if (!_salesCommunity && _lifeEvent != null) _lifeEventPreview(),
            if (!_salesCommunity) ...[
              _bodyField(maxBody),
              MentionSuggestions(controller: _body),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(child: FormatBar(controller: _body, focusNode: _focus)),
                  if (_canTextBackground)
                    TextButton.icon(
                      onPressed: () => setState(() => _showBackgrounds = !_showBackgrounds),
                      style: TextButton.styleFrom(
                        foregroundColor: _background != null || _showBackgrounds ? Tx.accent : Tx.muted,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 36),
                      ),
                      icon: const Icon(CupertinoIcons.paintbrush, size: 17),
                      label: Text(tr('Fondo'), style: Tx.body(13.5, weight: FontWeight.w600,
                          color: _background != null || _showBackgrounds ? Tx.accent : Tx.muted)),
                    ),
                ]),
              ),
              AnimatedSize(
                duration: Appearance.motionReduced(context) ? Duration.zero : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _showBackgrounds && _canTextBackground ? _backgroundPicker() : const SizedBox(width: double.infinity),
              ),
            ],
            if (_salesCommunity && (_place != null || _locating)) _placePreview(),
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Tx.alpha(Tx.danger, .1), borderRadius: BorderRadius.circular(14), border: Border.all(color: Tx.alpha(Tx.danger, .35))),
                child: Text(_error!, style: Tx.body(13.5, color: Tx.text)),
              ),
            if (!_salesCommunity && (_place != null || _locating)) _placePreview(),
            if (_preparingVideo || _preparingGif)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  const CupertinoActivityIndicator(radius: 9),
                  const SizedBox(width: 10),
                  Text(_preparingGif ? tr('Preparando el GIF…') : tr('Preparando el video…'), style: Tx.body(13.5, color: Tx.muted)),
                ]),
              ),
            if (_hasFiles) _attachments(),
            if (!_salesCommunity && _gif != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Stack(clipBehavior: Clip.none, children: [
                  GifView(gif: _gif!, maxWidth: _gif!.isSticker ? 148 : 240, maxHeight: _gif!.isSticker ? 148 : 240),
                  Positioned(top: 6, right: 6, child: _RemoveButton(onTap: () => setState(() => _gif = null))),
                ]),
              ),
            if (!_salesCommunity && _event != null) _eventPreview(),
            if (!_salesCommunity && _poll != null && !_editing && !_sharing) _pollEditor(),
            if (!_salesCommunity && _song != null && !_songRemoved)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(children: [
                  Expanded(child: SongChip(song: _song!.song.withClip(_song!.start), playKey: 'composer', clip: true)),
                  IconButton(
                    onPressed: () => setState(() {
                      songPlayer.stop('composer');
                      if (_editing && widget.edit!.song != null) _songRemoved = true;
                      _song = null;
                      _songSync = false;
                    }),
                    icon: Icon(CupertinoIcons.xmark_circle_fill, color: Tx.muted),
                  ),
                ]),
              ),
            if (_canPlaylist && _video != null && _playlistIds.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: GestureDetector(
                  onTap: _choosePlaylists,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(14), border: Border.all(color: Tx.borderStrong)),
                    child: Row(children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(10)),
                        child: const Icon(CupertinoIcons.list_bullet_below_rectangle, color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _playlistIds.length == 1
                              ? tr('Se agregará a 1 lista al publicar')
                              : tr('Se agregará a {n} listas al publicar', {'n': '${_playlistIds.length}'}),
                          style: Tx.body(14.5, weight: FontWeight.w600),
                        ),
                      ),
                      Icon(CupertinoIcons.chevron_right, size: 16, color: Tx.muted),
                    ]),
                  ),
                ),
              ),
            if (_sharing) ...[
              const SizedBox(height: 12),
              _SharePreview(post: widget.share!),
            ],
            if (_editing && _hasExistingVideo)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(tr('El video no se puede cambiar al editar. Puedes editar el texto.'), style: Tx.body(12.5, color: Tx.subtle)),
              ),
            if (GroupInviteCard.extractCode(_body.text) case final code?)
              GroupInviteCard(code: code, padding: const EdgeInsets.only(top: 12), interactive: false),
            if (YouTubeCard.extractId(_body.text) case final ytId?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: YouTubeCard(key: ValueKey(ytId), videoId: ytId, interactive: false),
              )
            else if (!_hasFiles && GroupInviteCard.extractCode(_body.text) == null && LinkPreviewCard.firstUrl(_body.text) != null)
              if (LinkPreviewCard.firstUrl(_body.text) case final link?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: LinkPreviewCard(url: link, delay: const Duration(milliseconds: 700)),
              ),
            if (_scheduledAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(Tx.radiusMd),
                    onTap: _chooseSchedule,
                    child: Ink(
                      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                      decoration: BoxDecoration(gradient: Tx.brandSoft, borderRadius: BorderRadius.circular(Tx.radiusMd)),
                      child: Row(children: [
                        Icon(CupertinoIcons.calendar_badge_plus, size: 20, color: Tx.accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(tr('Se publicará'), style: Tx.body(12, color: Tx.muted)),
                            Text(scheduleLabel(_scheduledAt!), style: Tx.body(14.5, weight: FontWeight.w600)),
                          ]),
                        ),
                        IconButton(
                          tooltip: tr('Quitar programación'),
                          onPressed: () => setState(() => _scheduledAt = null),
                          icon: Icon(CupertinoIcons.xmark, size: 16, color: Tx.muted),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            if (_temporary || _spoiler || _adult)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  if (_temporary)
                    _activeOption(CupertinoIcons.time, tr('Temporal · 24 horas'), () => setState(() => _temporary = false)),
                  if (_spoiler)
                    _activeOption(CupertinoIcons.eye_slash, tr('Contenido oculto'), () => setState(() => _spoiler = false)),
                  if (_adult)
                    _activeOption(CupertinoIcons.exclamationmark_circle, tr('Contenido +18'), () => setState(() => _adult = false)),
                ]),
              ),
          ]),
        ),
        if (canMedia && _salesCommunity)
          GlassStrip(
            child: Padding(
            padding: EdgeInsets.fromLTRB(10, 8, 10, 8 + MediaQuery.of(context).padding.bottom * (MediaQuery.of(context).viewInsets.bottom > 0 ? 0 : 1)),
            child: Row(children: [
              Expanded(
                child: Row(children: [
                  if (canAddPhotos)
                    _MediaTool(onTap: () => _openLibrary()),
                  _Tool(icon: CupertinoIcons.location_solid, onTap: _chooseLocation, active: _place != null, tooltip: tr('Ubicación precisa')),
                  _Tool(icon: CupertinoIcons.calendar_badge_plus, onTap: _chooseSchedule, active: _scheduledAt != null, tooltip: tr('Programar')),
                ]),
              ),
              if (_mediaSlotsUsed > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 6, right: 8),
                  child: Text('$_mediaSlotsUsed/$_maxFiles', style: Tx.body(13, color: Tx.subtle)),
                ),
            ]),
          ),
          )
        else if (canMedia || canSong)
          GlassStrip(
            child: Padding(
            padding: EdgeInsets.fromLTRB(10, 6, 10, 8 + MediaQuery.of(context).padding.bottom * (MediaQuery.of(context).viewInsets.bottom > 0 ? 0 : 1)),
            child: Row(children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    if (canMedia && (canAddPhotos || _video != null))
                      _MediaTool(onTap: () => _openLibrary(), active: _video != null),
                    if (canMedia && !_editing && !_isThread) ...[
                      _Tool(label: 'GIF', onTap: _chooseGif, active: _images.any((e) => e.path.toLowerCase().endsWith('.gif')), tooltip: 'GIF'),
                      if (context.read<AppState>().feature('gifs'))
                        _Tool(icon: CupertinoIcons.smiley, onTap: _chooseSticker, active: _gif?.isSticker ?? false, tooltip: tr('Sticker')),
                    ],
                    if (canSong && !_isThread) _Tool(icon: CupertinoIcons.music_note_2, onTap: _chooseSong, active: _song != null, tooltip: tr('Música')),
                    if (!_isThread) _Tool(icon: CupertinoIcons.at, onTap: _insertMention, tooltip: tr('Mencionar')),
                    if (!_editing && !_sharing)
                      _Tool(icon: CupertinoIcons.calendar_badge_plus, onTap: _chooseSchedule, active: _scheduledAt != null, tooltip: tr('Programar')),
                    _Tool(icon: CupertinoIcons.plus, onTap: _moreOptions, active: _temporary || _spoiler || _adult || _place != null || _poll != null || _event != null || _lifeEvent != null, tooltip: tr('Más opciones')),
                  ]),
                ),
              ),
              if (canMedia && _mediaSlotsUsed > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 6, right: 8),
                  child: Text('$_mediaSlotsUsed/$_maxFiles', style: Tx.body(13, color: Tx.subtle)),
                ),
            ]),
          ),
          ),
      ]),
    ),
    );
  }

  Widget _bodyField(int maxBody) {
    final bg = _canTextBackground ? _background : null;
    final field = TextField(
      controller: _body,
      focusNode: _focus,
      autofocus: !_editing,
      maxLength: maxBody,
      minLines: bg != null ? 4 : (_format == 'thread' ? 8 : 5),
      maxLines: null,
      textCapitalization: TextCapitalization.sentences,
      textAlign: bg != null ? TextAlign.center : TextAlign.start,
      style: bg != null
          ? Tx.display(22, color: Colors.white)
          : (_format == 'thread' ? Tx.body(18, height: 1.5) : Tx.body(17, height: 1.45)),
      decoration: InputDecoration(
        border: InputBorder.none,
        hintText: _sharing
            ? tr('Añade un comentario (opcional)')
            : _format == 'thread'
                ? tr('Desarrolla tu idea… usa #hashtags y @menciones')
                : (_poll != null ? tr('Escribe la pregunta de tu encuesta…') : tr('¿Qué novedades hay?')),
        hintStyle: bg != null ? Tx.display(20, color: Colors.white70) : Tx.body(17, color: Tx.subtle),
        counterStyle: Tx.body(11.5, color: bg != null ? Colors.white70 : Tx.subtle),
      ),
    );
    if (bg == null) return field;
    return Container(
      constraints: const BoxConstraints(minHeight: 240),
      alignment: Alignment.center,
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
      decoration: BoxDecoration(
        gradient: Tx.storyBackground(bg),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(50), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: RadialGradient(
                  center: const Alignment(0.15, -0.35),
                  radius: 1.15,
                  colors: [Colors.white.withAlpha(38), Colors.transparent],
                ),
              ),
            ),
          ),
          field,
        ],
      ),
    );
  }

  Widget _pollEditor() {
    final options = _poll!;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
      decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(18), border: Border.all(color: Tx.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(CupertinoIcons.chart_bar_alt_fill, size: 18, color: Tx.accent),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('Encuesta'), style: Tx.body(15, weight: FontWeight.w700))),
          IconButton(
            onPressed: _togglePoll,
            tooltip: tr('Quitar encuesta'),
            icon: Icon(CupertinoIcons.xmark_circle_fill, color: Tx.muted),
          ),
        ]),
        for (var i = 0; i < options.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: options[i],
                  maxLength: 80,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: fieldDecoration(tr('Respuesta {n}', {'n': i + 1})).copyWith(counterText: ''),
                ),
              ),
              if (options.length > 2)
                IconButton(
                  onPressed: () => setState(() => options.removeAt(i).dispose()),
                  tooltip: tr('Quitar respuesta'),
                  icon: Icon(CupertinoIcons.minus_circle, color: Tx.muted),
                ),
            ]),
          ),
        if (options.length < _pollMax)
          TextButton.icon(
            onPressed: () => setState(() => options.add(EmojiEditingController())),
            icon: const Icon(CupertinoIcons.add, size: 16),
            label: Text(tr('Añadir respuesta')),
          ),
        const SizedBox(height: 6),
        Text(tr('Duración'), style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.muted)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, children: [
          for (final d in _pollDurations)
            PillChip(
              label: d == 1 ? tr('{n} día', {'n': 1}) : tr('{n} días', {'n': d}),
              selected: _pollDays == d,
              onTap: () => setState(() => _pollDays = d),
            ),
        ]),
      ]),
    );
  }

  Widget _formatSelector() {
    Widget segment(String value, String label, IconData icon) {
      final selected = _format == value;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _setFormat(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: selected ? Tx.brand : null,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 15, color: selected ? Colors.white : Tx.onGlassMuted),
            const SizedBox(width: 6),
            Text(label, style: Tx.body(13.5, weight: FontWeight.w600, color: selected ? Colors.white : Tx.onGlassMuted)),
          ]),
        ),
      );
    }

    final row = Row(mainAxisSize: MainAxisSize.min, children: [
      segment('post', tr('Publicación'), CupertinoIcons.square_pencil),
      const SizedBox(width: 2),
      segment('thread', tr('Hilo'), CupertinoIcons.text_quote),
    ]);
    if (Appearance.instance.liquidGlass) {
      return LiquidGlassPane(borderRadius: BorderRadius.circular(16), padding: const EdgeInsets.all(3), child: row);
    }
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: Tx.border)),
      child: row,
    );
  }

  Widget _activeOption(IconData icon, String label, VoidCallback onRemove) => GestureDetector(
        onTap: onRemove,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(12), border: Border.all(color: Tx.border)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 14, color: Tx.muted),
            const SizedBox(width: 6),
            Text(label, style: Tx.body(12.5, weight: FontWeight.w500, color: Tx.text)),
            const SizedBox(width: 6),
            Icon(CupertinoIcons.xmark, size: 11, color: Tx.subtle),
          ]),
        ),
      );

  Future<void> _moreOptions() async {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    final add = <SheetAction>[
      if (!_isThread) SheetAction(tr('Ubicación'), CupertinoIcons.location_solid, _chooseLocation),
      if (!_isThread) SheetAction(tr('Acontecimiento'), CupertinoIcons.star_circle, _chooseLifeEvent),
      if (!_isThread) SheetAction(tr('Evento'), CupertinoIcons.calendar_badge_plus, _editEvent),
      if (!_isThread) SheetAction(tr('Encuesta'), CupertinoIcons.chart_bar_alt_fill, _togglePoll),
      if (_canPlaylist && _video != null) SheetAction(tr('Lista de reproducción'), CupertinoIcons.list_bullet_below_rectangle, _choosePlaylists),
      if (!_editing && !_isThread && (XmasApi.cachedSeason?.isActive ?? false))
        SheetAction(tr('Crear publicación de REGALOS DE NAVIDAD'), CupertinoIcons.gift, _openXmas),
    ];
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
        Widget heading(String text) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: Text(text, style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.subtle)),
            );
        Widget toggle(IconData icon, String title, String subtitle, bool value, Future<void> Function() change) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(children: [
                Icon(icon, size: 21, color: Tx.muted),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: Tx.body(15, weight: FontWeight.w500)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: Tx.body(12.5, color: Tx.subtle)),
                  ]),
                ),
                const SizedBox(width: 8),
                TxSwitch(
                  value: value,
                  onChanged: (_) async {
                    await change();
                    if (ctx.mounted) refresh(() {});
                  },
                ),
              ]),
            );
        return SheetFrame(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .78),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                  child: Text(tr('Opciones de la publicación'), style: Tx.display(18)),
                ),
                if (add.isNotEmpty) heading(tr('Añadir')),
                for (final a in add)
                  InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      a.onTap();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      child: Row(children: [
                        Icon(a.icon, size: 21, color: Tx.muted),
                        const SizedBox(width: 14),
                        Expanded(child: Text(a.label, style: Tx.body(15, weight: FontWeight.w500))),
                        Icon(CupertinoIcons.chevron_right, size: 14, color: Tx.subtle),
                      ]),
                    ),
                  ),
                if (!_editing && !_sharing) ...[
                  heading(tr('Cuándo publicar')),
                  InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      _chooseSchedule();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      child: Row(children: [
                        Icon(CupertinoIcons.calendar_badge_plus, size: 21, color: _scheduledAt != null ? Tx.accent : Tx.muted),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(tr('Programar'), style: Tx.body(15, weight: FontWeight.w500)),
                            const SizedBox(height: 2),
                            Text(
                              _scheduledAt != null ? scheduleLabel(_scheduledAt!) : tr('Elige la fecha y hora en que se publicará'),
                              style: Tx.body(12.5, color: _scheduledAt != null ? Tx.accent : Tx.subtle),
                            ),
                          ]),
                        ),
                        Icon(CupertinoIcons.chevron_right, size: 14, color: Tx.subtle),
                      ]),
                    ),
                  ),
                  heading(tr('Visibilidad del contenido')),
                  toggle(CupertinoIcons.eye_slash, tr('Ocultar con partículas'), tr('Se muestra cuando alguien lo toca'), _spoiler,
                      () async => setState(() => _spoiler = !_spoiler)),
                  toggle(CupertinoIcons.time, tr('Publicación temporal'), tr('Se archiva a las 24 horas'), _temporary, _toggleTemporary),
                  if (!_salesCommunity)
                    toggle(CupertinoIcons.exclamationmark_circle, tr('Contenido para adultos (+18)'), tr('No se muestra a menores de edad'), _adult,
                        () async => setState(() => _adult = !_adult)),
                ],
              ]),
            ),
          ),
        );
      }),
    );
  }

  Future<void> _chooseSchedule() async {
    FocusScope.of(context).unfocus();
    final at = await pickSchedule(context, initial: _scheduledAt);
    if (at != null && mounted) {
      setState(() {
        _scheduledAt = at;
        _error = null;
      });
    }
  }

  Future<void> _toggleTemporary() async {
    if (_temporary) {
      setState(() => _temporary = false);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('trevix_temporary_intro') != true && mounted) {
      final ok = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: Tx.surface1,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 42, height: 4, decoration: BoxDecoration(color: Tx.borderStrong, borderRadius: BorderRadius.circular(99))),
            const SizedBox(height: 22),
            const Icon(CupertinoIcons.time, size: 54),
            const SizedBox(height: 16),
            Text(tr('Comparte publicaciones que no duren para siempre'), textAlign: TextAlign.center, style: Tx.display(26, weight: FontWeight.w800)),
            const SizedBox(height: 12),
            Text(
              tr('Las publicaciones temporales se archivan después de 24 horas. Solo tú puedes ver quién respondió.'),
              textAlign: TextAlign.center,
              style: Tx.body(15, color: Tx.muted, height: 1.4),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: GradientButton(label: tr('Aceptar'), height: 50, onPressed: () => Navigator.pop(ctx, true)),
            ),
          ]),
        ),
      );
      if (ok != true) return;
      await prefs.setBool('trevix_temporary_intro', true);
    }
    if (mounted) setState(() => _temporary = true);
  }

  Widget _backgroundPicker() {
    final backgrounds = asMap(context.read<AppState>().config['story_backgrounds']);
    final fallback = [
      'violet', 'blue', 'midnight', 'sunset', 'ocean', 'graphite',
      'rose', 'peach', 'mint', 'lime', 'candy', 'aurora', 'ember', 'lavender', 'sky',
    ];
    final keys = backgrounds.isEmpty ? fallback : backgrounds.keys.toList();

    Widget swatch({String? key, required String label}) {
      final selected = _background == key;
      return Tooltip(
        message: label,
        child: GestureDetector(
          onTap: () {
            if (key != null && !_canTextBackground) {
              toast(context, tr('El fondo de color va solo con texto: quita fotos, video, GIF, música o encuesta.'), error: true);
              return;
            }
            setState(() => _background = key);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 46,
            height: 46,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              gradient: key == null ? null : Tx.storyBackground(key),
              color: key == null ? Tx.surface3 : null,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? Tx.accent : Tx.borderStrong, width: selected ? 2.5 : 1),
              boxShadow: selected ? [BoxShadow(color: Tx.alpha(Tx.accent, .35), blurRadius: 10, offset: const Offset(0, 3))] : null,
            ),
            child: key == null
                ? Icon(CupertinoIcons.nosign, size: 18, color: Tx.muted)
                : (selected ? const Icon(CupertinoIcons.checkmark_alt, color: Colors.white, size: 18) : null),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                swatch(label: tr('Sin fondo')),
                for (final k in keys)
                  swatch(key: k, label: asStr(backgrounds[k]).isEmpty ? tr(storyBackgrounds[k] ?? k) : asStr(backgrounds[k])),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _lifeEventPreview() {
    final key = _lifeEvent!;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: Tx.alpha(Tx.purple, .12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Tx.alpha(Tx.purple500, .4)),
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(gradient: Tx.brand, shape: BoxShape.circle),
          child: Icon(lifeEventIcon(key), color: Colors.white, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: _chooseLifeEvent,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Acontecimiento importante'), style: Tx.body(12, color: Tx.muted)),
              Text(tr(_lifeEvents[key] ?? key), style: Tx.body(15.5, weight: FontWeight.w700)),
            ]),
          ),
        ),
        IconButton(onPressed: () => setState(() => _lifeEvent = null), icon: Icon(CupertinoIcons.xmark_circle_fill, color: Tx.muted)),
      ]),
    );
  }

  Widget _placePreview() {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Row(children: [
        Icon(CupertinoIcons.location_solid, size: 16, color: Tx.accent),
        const SizedBox(width: 6),
        Expanded(
          child: _locating
              ? Row(children: [
                  const CupertinoActivityIndicator(radius: 8),
                  const SizedBox(width: 8),
                  Text(tr('Buscando tu ubicación…'), style: Tx.body(13.5, color: Tx.muted)),
                ])
              : GestureDetector(
                  onTap: _chooseLocation,
                  child: TxEmojiText(_place!.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(14, weight: FontWeight.w600, color: Tx.accent)),
                ),
        ),
        if (!_locating && _place != null)
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _place = null),
            icon: Icon(CupertinoIcons.xmark_circle_fill, size: 20, color: Tx.muted),
          ),
      ]),
    );
  }

  Widget _eventPreview() {
    final e = _event!;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GestureDetector(
        onTap: _editEvent,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(20), border: Border.all(color: Tx.borderStrong)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Stack(children: [
              SizedBox(
                height: 120,
                width: double.infinity,
                child: e.cover != null
                    ? Image.file(File(e.cover!.path), fit: BoxFit.cover)
                    : Container(decoration: const BoxDecoration(gradient: LinearGradient(colors: [Tx.purple700, Tx.blue]))),
              ),
              Positioned(top: 8, right: 8, child: _RemoveButton(onTap: () => setState(() => _event = null))),
            ]),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(eventWhen(e.startsAt, e.endsAt).toUpperCase(), style: Tx.body(12, weight: FontWeight.w700, color: Tx.accent)),
                const SizedBox(height: 4),
                Text(e.title, style: Tx.display(17)),
                const SizedBox(height: 4),
                Row(children: [
                  Icon(CupertinoIcons.location_solid, size: 14, color: Tx.muted),
                  const SizedBox(width: 4),
                  Expanded(child: Text(e.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13.5, color: Tx.muted))),
                ]),
                const SizedBox(height: 6),
                Text(tr('Toca para editar'), style: Tx.body(12, color: Tx.subtle)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _attachments() {
    final kept = _keptMedia;
    final items = <Widget>[
      for (final m in kept)
        _Thumb(
          child: m.isVideo
              ? Stack(fit: StackFit.expand, children: [
                  ColoredBox(color: Tx.surface3),
                  if (m.posterUrl != null || m.url.isNotEmpty) NetImage(m.posterUrl ?? m.url, fit: BoxFit.cover),
                  const Center(child: Icon(CupertinoIcons.play_circle_fill, color: Colors.white, size: 40)),
                ])
              : NetImage(m.url, fit: BoxFit.cover),
          onRemove: m.id == null
              ? null
              : () => setState(() {
                    _removedMediaIds.add(m.id!);
                  }),
        ),
      for (var i = 0; i < _images.length; i++)
        _Thumb(
          onTap: () => _editImage(_images[i]),
          child: Stack(fit: StackFit.expand, children: [
            Image.file(File(_images[i].path), fit: BoxFit.cover, gaplessPlayback: true),
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(color: Colors.black.withAlpha(150), borderRadius: BorderRadius.circular(10)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(CupertinoIcons.pencil, color: Colors.white, size: 12),
                  if (PostImageEdit.isGif(_images[i].path)) ...[
                    const SizedBox(width: 3),
                    Text('GIF', style: TxDark.body(10.5, weight: FontWeight.w700, color: Colors.white)),
                  ],
                ]),
              ),
            ),
          ]),
          onRemove: () => setState(() => _imageEdits.remove(_images.removeAt(i).path)),
        ),
      if (_video != null)
        _Thumb(
          onTap: () {
            final v = _video;
            if (v != null) _previewVideo(v.path);
          },
          child: Stack(fit: StackFit.expand, children: [
            ColoredBox(color: Tx.surface3),
            if (_poster != null) filtered(_reelFilter, Image.file(File(_poster!), fit: BoxFit.cover)),
            const Center(child: Icon(CupertinoIcons.play_circle_fill, color: Colors.white, size: 40)),
            Positioned(
              left: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: Colors.black.withAlpha(150), borderRadius: BorderRadius.circular(8)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const TxIcon(TxGlyph.reels, size: 12, color: Colors.white, stroke: 2.2),
                  const SizedBox(width: 4),
                  Text(_videoSeconds != null ? clockText(_videoSeconds!) : 'Reel', style: TxDark.body(11.5, weight: FontWeight.w700, color: Colors.white)),
                ]),
              ),
            ),
          ]),
          onRemove: () => setState(() {
            _video = null;
            _poster = null;
            _videoSeconds = null;
            _reelFilter = null;
            _songSync = false;
            _playlistIds = {};
          }),
        ),
    ];
    final list = SizedBox(
      height: 150,
      child: ReorderableListView(
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: true,
        onReorderItem: (from, to) {
          if (_video != null || kept.isNotEmpty) return;
          setState(() {
            final item = _images.removeAt(from);
            _images.insert(to, item);
          });
        },
        children: [
          for (var i = 0; i < items.length; i++) KeyedSubtree(key: ValueKey('att-$i-${_images.length}-${kept.length}-${_removedMediaIds.length}'), child: items[i]),
        ],
      ),
    );
    if (_images.length < 2 || _video != null) return list;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      list,
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _collageFromImages,
          icon: Icon(CupertinoIcons.square_grid_2x2, size: 17, color: Tx.muted),
          label: Text(tr('Crear collage'), style: Tx.body(13.5, weight: FontWeight.w600, color: Tx.muted)),
        ),
      ),
    ]);
  }

  Widget _salesListingForm() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(18), border: Border.all(color: Tx.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(CupertinoIcons.cart, color: Tx.accent, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('Datos del producto'), style: Tx.body(15, weight: FontWeight.w700))),
          ]),
          const SizedBox(height: 6),
          Text(tr('Solo imágenes. Usa los botones de abajo para fotos y ubicación GPS.'), style: Tx.body(12.5, color: Tx.muted)),
          const SizedBox(height: 12),
          TextField(
            controller: _listingTitle,
            style: Tx.body(16),
            textCapitalization: TextCapitalization.sentences,
            decoration: fieldDecoration(tr('Nombre del producto'), label: tr('Título')),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _listingDescription,
            style: Tx.body(16, height: 1.4),
            minLines: 4,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: fieldDecoration(tr('Detalles, estado, talla, entrega…'), label: tr('Descripción')),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _listingPrice,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: Tx.body(16),
            decoration: fieldDecoration(tr('Ej. 150000'), label: tr('Precio (COP)')),
          ),
          const SizedBox(height: 10),
          Text(tr('Categoría'), style: Tx.body(13, color: Tx.muted)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final cat in _productCategories)
                PillChip(
                  label: tr(cat),
                  selected: _listingCategory == cat,
                  onTap: () => setState(() => _listingCategory = cat),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(tr('Cómo te contactan'), style: Tx.body(13, color: Tx.muted)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: PillChip(
                label: tr('Mensaje TREVIX'),
                icon: CupertinoIcons.chat_bubble,
                selected: _listingContactType == 'message',
                onTap: () => setState(() => _listingContactType = 'message'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: PillChip(
                label: 'WhatsApp',
                icon: CupertinoIcons.phone,
                selected: _listingContactType == 'whatsapp',
                onTap: () => setState(() => _listingContactType = 'whatsapp'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: PillChip(
                label: tr('Teléfono'),
                icon: CupertinoIcons.phone_fill,
                selected: _listingContactType == 'phone',
                onTap: () => setState(() => _listingContactType = 'phone'),
              ),
            ),
          ]),
          if (_listingContactType != 'message') ...[
            const SizedBox(height: 10),
            TextField(
              controller: _listingContact,
              keyboardType: TextInputType.phone,
              style: Tx.body(16),
              decoration: fieldDecoration(
                _listingContactType == 'whatsapp' ? '+57 300 000 0000' : '+57 …',
                label: _listingContactType == 'whatsapp' ? 'WhatsApp' : tr('Teléfono'),
              ),
            ),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _locating ? null : _chooseLocation,
            icon: Icon(_place != null ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.location_solid, size: 18, color: Tx.accent),
            label: TxEmojiText(
              _place?.name.isNotEmpty == true ? _place!.name : tr('Ubicación precisa (GPS)'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ]),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.child, this.onRemove, this.onTap});

  final Widget child;
  final VoidCallback? onRemove;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = ClipRRect(borderRadius: BorderRadius.circular(16), child: SizedBox(width: 120, height: 150, child: child));
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Stack(children: [
        onTap != null ? GestureDetector(onTap: onTap, child: content) : content,
        if (onRemove != null)
          Positioned(
            top: 6,
            right: 6,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: Colors.black.withAlpha(160), shape: BoxShape.circle),
                child: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 14),
              ),
            ),
          ),
      ]),
    );
  }
}

class _VideoPreviewDialog extends StatefulWidget {
  const _VideoPreviewDialog({required this.path});
  final String path;

  @override
  State<_VideoPreviewDialog> createState() => _VideoPreviewDialogState();
}

class _VideoPreviewDialogState extends State<_VideoPreviewDialog> {
  late final VideoPlayerController _c = VideoPlayerController.file(File(widget.path));
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _c.initialize().then((_) {
      if (!mounted) return;
      _c.setLooping(true);
      _c.play();
      setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _toggle() {
    if (!_ready) return;
    _c.value.isPlaying ? _c.pause() : _c.play();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return TxDark.scope(
      context,
      SafeArea(
        child: Stack(children: [
          Center(
            child: _ready
                ? GestureDetector(
                    onTap: _toggle,
                    child: AspectRatio(
                      aspectRatio: _c.value.aspectRatio > 0 ? _c.value.aspectRatio : 9 / 16,
                      child: Stack(alignment: Alignment.center, children: [
                        VideoPlayer(_c),
                        if (!_c.value.isPlaying)
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: Colors.black.withAlpha(140), shape: BoxShape.circle),
                            child: const Icon(CupertinoIcons.play_fill, color: Colors.white, size: 36),
                          ),
                      ]),
                    ),
                  )
                : const Loading(),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: IconButton(
              onPressed: () => Navigator.pop(context),
              icon: Appearance.instance.liquidGlass
                  ? const MediaGlass(
                      radius: 18,
                      padding: EdgeInsets.all(8),
                      child: Icon(CupertinoIcons.xmark, color: Colors.white, size: 20),
                    )
                  : Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: Colors.black.withAlpha(150), shape: BoxShape.circle),
                      child: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 20),
                    ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({this.icon, this.label, required this.onTap, this.active = false, this.tooltip});

  final IconData? icon;
  final String? label;
  final VoidCallback onTap;
  final bool active;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    Widget glyph(Color? color) => label != null
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: color ?? Colors.white, width: 1.6)),
            child: Text(label!, style: Tx.body(11.5, weight: FontWeight.w800, color: color ?? Colors.white)),
          )
        : Icon(icon, size: 24, color: color);
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: active
          ? ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (b) => Tx.brandText.createShader(Offset.zero & b.size),
              child: glyph(null),
            )
          : glyph(Tx.onGlassMuted),
    );
  }
}

class _MediaTool extends StatelessWidget {
  const _MediaTool({required this.onTap, this.active = false});

  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final content = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(CupertinoIcons.photo_on_rectangle, size: 20, color: Tx.accent),
      const SizedBox(width: 6),
      Text(active ? tr('Editar video') : tr('Galería'), style: Tx.body(13.5, weight: FontWeight.w600, color: Tx.accent)),
    ]);
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 6),
      child: Tooltip(
        message: tr('Añadir fotos o videos'),
        child: LiquidGlassPress(
          compress: true,
          child: GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Appearance.instance.liquidGlass
                ? LiquidGlassPane(
                    borderRadius: BorderRadius.circular(16),
                    refraction: true,
                    fill: Tx.alpha(Tx.isDark ? TxDark.surface1 : Colors.white, .18),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    child: content,
                  )
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(color: Tx.surface3, borderRadius: BorderRadius.circular(16)),
                    child: content,
                  ),
          ),
        ),
      ),
    );
  }
}

class _RemoveButton extends StatelessWidget {
  const _RemoveButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (Appearance.instance.liquidGlass) {
      return GestureDetector(
        onTap: onTap,
        child: const MediaGlass(
          radius: 12,
          padding: EdgeInsets.all(5),
          opacity: .5,
          child: Icon(CupertinoIcons.xmark, color: Colors.white, size: 14),
        ),
      );
    }
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: Colors.black.withAlpha(160), shape: BoxShape.circle),
        child: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 14),
      ),
    );
  }
}

class _MiniSelect extends StatelessWidget {
  const _MiniSelect({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Tx.border),
          color: Tx.surface2,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: Tx.muted),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.text)),
          ),
          if (onTap != null) ...[const SizedBox(width: 3), Icon(CupertinoIcons.chevron_down, size: 11, color: Tx.muted)],
        ]),
      ),
    );
  }
}

class _SharePreview extends StatelessWidget {
  const _SharePreview({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(18), border: Border.all(color: Tx.borderStrong)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Avatar(user: post.user, size: 32),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            NameLine(user: post.user, size: 14),
            if (post.body.isNotEmpty) ...[
              const SizedBox(height: 4),
              TxEmojiText(plainText(post.body), maxLines: 4, overflow: TextOverflow.ellipsis, style: Tx.body(14, color: Tx.muted)),
            ],
          ]),
        ),
        if (post.media.isNotEmpty && !post.media.first.isVideo) ...[
          const SizedBox(width: 10),
          NetImage(post.media.first.url, width: 56, height: 56, radius: 10),
        ],
      ]),
    );
  }
}

/// Elegir dónde publicar: el perfil o una comunidad de la que se es miembro.
class _CommunityPicker extends StatefulWidget {
  const _CommunityPicker();

  @override
  State<_CommunityPicker> createState() => _CommunityPickerState();
}

class _CommunityPickerState extends State<_CommunityPicker> {
  List<Community>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('communities', {'tab': 'mine'});
      setState(() => _items = res.list.map(Community.fromJson).where((c) => c.isMember).toList());
    } catch (e) {
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return SheetFrame(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .6),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: Text(tr('¿Dónde publicar?'), style: Tx.display(19))),
          ListTile(
            leading: Icon(CupertinoIcons.person_crop_circle, color: Tx.accent),
            title: Text(tr('Mi perfil'), style: Tx.body(15.5, weight: FontWeight.w600)),
            onTap: () => Navigator.pop(context, Community(id: 0, slug: '', name: '')),
          ),
          if (_error != null)
            ErrorState(error: _error!, onRetry: () {
              setState(() => _error = null);
              _load();
            })
          else if (items == null)
            const Loading()
          else if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(tr('Aún no perteneces a ninguna comunidad.'), style: Tx.body(14, color: Tx.muted)),
            )
          else
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final c in items)
                  ListTile(
                    leading: c.avatarUrl != null
                        ? NetImage(c.avatarUrl, width: 40, height: 40, radius: 12)
                        : Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(12)),
                            child: const Icon(CupertinoIcons.person_3_fill, color: Colors.white, size: 20),
                          ),
                    title: TxEmojiText(c.name, style: Tx.body(15, weight: FontWeight.w600)),
                    subtitle: Text(tr(c.category), style: Tx.body(12.5, color: Tx.muted)),
                    onTap: () => Navigator.pop(context, c),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }
}
