import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/song_chip.dart';
import '../../widgets/emoji_text.dart';

/// Edición staff de canción/sonido: título, artista, feat., portada y estadísticas.
Future<bool> showAdminSongStaffSheet(
  BuildContext context, {
  required Json song,
}) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AdminSongStaffSheet(song: song),
  );
  return ok == true;
}

class _AdminSongStaffSheet extends StatefulWidget {
  const _AdminSongStaffSheet({required this.song});

  final Json song;

  @override
  State<_AdminSongStaffSheet> createState() => _AdminSongStaffSheetState();
}

class _AdminSongStaffSheetState extends State<_AdminSongStaffSheet> {
  late final TextEditingController _title;
  late final TextEditingController _artist;
  late final TextEditingController _feat;
  final _picker = ImagePicker();
  String? _coverPath;
  bool _removeCover = false;
  bool _saving = false;

  int get _id => asInt(widget.song['id']);

  bool get _isOriginal => asStr(widget.song['source']) == 'original';

  String? get _coverUrl => asStrOrNull(widget.song['cover_path']);

  @override
  void initState() {
    super.initState();
    _title = EmojiEditingController(text: asStr(widget.song['title']));
    _artist = EmojiEditingController(text: asStr(widget.song['external_artist']));
    _feat = EmojiEditingController(text: asStr(widget.song['featuring']));
  }

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _feat.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    try {
      final file = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 90);
      if (file == null || !mounted) return;
      setState(() {
        _coverPath = file.path;
        _removeCover = false;
      });
    } catch (_) {
      if (mounted) toast(context, tr('No se pudo abrir la galería.'), error: true);
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty || title.toLowerCase() == 'sonido original') {
      toast(context, tr('Escribe un título distinto de «Sonido original».'), error: true);
      return;
    }
    if (_isOriginal && _coverPath == null && !_removeCover && !asBool(widget.song['cover_custom']) && (asStrOrNull(widget.song['cover_path'])?.isNotEmpty != true)) {
      toast(context, tr('Sube una portada para que pueda publicarse en la biblioteca.'), error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final fields = <String, String>{
        'title': title,
        if (_feat.text.trim().isNotEmpty) 'featuring': _feat.text.trim(),
        if (_isOriginal && _artist.text.trim().isNotEmpty) 'artist': _artist.text.trim(),
        if (_removeCover) 'remove_cover': '1',
      };
      final endpoint = 'admin/songs/$_id';
      final res = _coverPath != null
          ? await api.upload(endpoint, fields: fields, files: [Upload('cover', _coverPath!)])
          : await api.post(endpoint, Map<String, dynamic>.from(fields));
      if (!mounted) return;
      toast(context, asStr(res.map['message'], tr('Listo.')));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final uses = asInt(widget.song['uses_count']);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final artistName = _isOriginal && _artist.text.trim().isNotEmpty
        ? _artist.text.trim()
        : asStr(widget.song['display_name'], asStr(widget.song['username']));

    return SheetFrame(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(tr('Editar canción'), style: Tx.display(20))),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(CupertinoIcons.xmark_circle_fill, color: Tx.muted, size: 26),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Tx.surface2,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Tx.border),
              ),
              child: Row(
                children: [
                  _CoverPreview(
                    url: _coverPath != null ? null : _coverUrl,
                    file: _coverPath,
                    onTap: _pickCover,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(artistName.isNotEmpty ? artistName : '@${widget.song['username']}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(15, weight: FontWeight.w700)),
                        Text('@${widget.song['username']}', style: Tx.body(13, color: Tx.accent)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _StatPill(icon: CupertinoIcons.music_mic, label: tr('{n} usos', {'n': compact(uses)})),
                            _StatPill(
                              icon: CupertinoIcons.time,
                              label: clock(asInt(widget.song['duration_seconds'])),
                            ),
                            _StatPill(
                              icon: CupertinoIcons.doc,
                              label: fileSize(asInt(widget.song['size_bytes'])),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              maxLength: 100,
              style: Tx.body(15),
              decoration: fieldDecoration(tr('Título en la biblioteca')),
            ),
            if (_isOriginal) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _artist,
                maxLength: 120,
                style: Tx.body(15),
                decoration: fieldDecoration(tr('Artista mostrado')),
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _feat,
              maxLength: 120,
              style: Tx.body(15),
              decoration: fieldDecoration(tr('Artistas invitados (feat.)')),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SoftButton(
                    label: tr('Elegir portada'),
                    icon: CupertinoIcons.photo,
                    onPressed: _saving ? null : _pickCover,
                  ),
                ),
                if (_coverUrl != null || _coverPath != null) ...[
                  const SizedBox(width: 10),
                  SoftButton(
                    label: tr('Quitar'),
                    icon: CupertinoIcons.trash,
                    color: Tx.danger,
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _coverPath = null;
                              _removeCover = true;
                            }),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 18),
            GradientButton(
              label: tr('Guardar cambios'),
              icon: CupertinoIcons.checkmark_alt,
              height: 48,
              loading: _saving,
              onPressed: _saving ? null : _save,
            ),
            const SizedBox(height: 8),
            Text(
              tr('Los cambios se reflejan en la biblioteca y en los reels que usen este audio.'),
              style: Tx.body(12.5, color: Tx.muted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverPreview extends StatelessWidget {
  const _CoverPreview({this.url, this.file, required this.onTap});

  final String? url;
  final String? file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (file != null) {
      child = ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.file(File(file!), width: 72, height: 72, fit: BoxFit.cover),
      );
    } else if (url != null && url!.startsWith('http')) {
      child = SongCover(url: url, size: 72, radius: 14);
    } else {
      child = Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(14)),
        child: Icon(CupertinoIcons.music_note_2, color: Colors.white, size: 28),
      );
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(14), child: child),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Tx.alpha(Tx.accentSoft, .12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Tx.alpha(Tx.accentSoft, .25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Tx.accentSoft),
          const SizedBox(width: 4),
          Text(label, style: Tx.body(11.5, weight: FontWeight.w600, color: Tx.muted)),
        ],
      ),
    );
  }
}