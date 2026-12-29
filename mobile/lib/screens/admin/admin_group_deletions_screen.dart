import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/api.dart';
import '../../core/appearance.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/paged.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/emoji_text.dart';
import '../../widgets/media.dart';
import '../../widgets/paged_view.dart';
import '../../widgets/tx_refresh.dart';
import 'admin_appeals_screen.dart';
import 'admin_user_screen.dart';

const _categories = {
  'illegal': 'Contenido ilegal',
  'explicit': 'Contenido explícito',
  'violence': 'Violencia',
  'harassment': 'Acoso u odio',
  'scam': 'Estafa o spam',
  'other': 'Otra infracción',
};

const _parts = {
  'posts': 'No publicar',
  'messages': 'No enviar mensajes',
  'comments': 'No comentar',
  'stories': 'No subir stories',
  'gifts': 'No enviar regalos',
  'profile': 'No cambiar el perfil',
  'communities': 'No unirse a grupos/comunidades',
};

/// Restricciones sugeridas según la norma incumplida; el administrador puede cambiarlas.
const _suggested = {
  'illegal': {'posts', 'messages', 'comments', 'stories'},
  'explicit': {'posts', 'stories', 'messages'},
  'violence': {'posts', 'stories', 'comments'},
  'harassment': {'messages', 'comments'},
  'scam': {'messages', 'comments', 'posts'},
  'other': {'posts'},
};

String _decisionLabel(String d) => switch (d) {
      'clean' => tr('Sin sanción'),
      'restrict' => tr('Restricción parcial'),
      'suspend' => tr('Suspensión'),
      'delete' => tr('Eliminación de cuentas'),
      _ => tr('Pendiente'),
    };

Color _decisionColor(String d) => switch (d) {
      'clean' => Tx.success,
      'restrict' => Tx.warning,
      _ => Tx.danger,
    };

String _title(Json r) => asStr(r['title']).isEmpty ? tr('Grupo sin nombre') : asStr(r['title']);

class _GroupAvatar extends StatelessWidget {
  const _GroupAvatar(this.review, {this.size = 44});
  final Json review;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = asStrOrNull(review['avatar_url']);
    if (url != null) return NetImage(url, width: size, height: size, radius: size / 2);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(gradient: Tx.brand, shape: BoxShape.circle),
      child: Icon(CupertinoIcons.person_3_fill, color: Colors.white, size: size * .45),
    );
  }
}

/// Grupos cuyo creador pidió eliminarlos: el equipo revisa su contenido antes del borrado.
class AdminGroupDeletionsScreen extends StatefulWidget {
  const AdminGroupDeletionsScreen({super.key});

  @override
  State<AdminGroupDeletionsScreen> createState() => _AdminGroupDeletionsScreenState();
}

class _AdminGroupDeletionsScreenState extends State<AdminGroupDeletionsScreen> {
  String _status = 'pending';
  late Paged<Json> _list = _make();

  Paged<Json> _make() => Paged<Json>('admin/group-deletions', (j) => j, query: {'status': _status});

  void _reload([String? status]) {
    final old = _list;
    setState(() {
      _status = status ?? _status;
      _list = _make();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GlassBar(title: tr('Grupos en eliminación')),
      body: PagedView<Json>(
        paged: _list,
        header: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Text(
                tr('Revisa el contenido de cada grupo antes de eliminarlo. Si incumple las normas, puedes sancionar a su creador, administradores y moderadores.'),
                style: Tx.body(13, color: Tx.muted),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                children: [
                  PillChip(label: tr('Pendientes'), selected: _status == 'pending', onTap: () => _reload('pending')),
                  const SizedBox(width: 8),
                  PillChip(label: tr('Revisados'), selected: _status == 'resolved', onTap: () => _reload('resolved')),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
        empty: EmptyState(
          icon: CupertinoIcons.checkmark_shield,
          title: _status == 'pending' ? tr('No hay grupos por revisar') : tr('Aún no se revisó ningún grupo'),
        ),
        itemBuilder: (context, r, _) {
          final requester = asStrOrNull(asMap(r['requester'])['username']);
          final resolved = asStr(r['status']) == 'resolved';
          return AdminQueueCard(
            leading: _GroupAvatar(r),
            title: _title(r),
            subtitle: resolved
                ? _decisionLabel(asStr(r['decision']))
                : tr('{n} miembros', {'n': asInt(r['members_count'])}),
            meta: [
              if (requester != null) '@$requester',
              timeAgo(asDate(resolved ? r['reviewed_at'] : r['created_at'])),
            ].join(' · '),
            body: resolved ? asStrOrNull(r['reason']) : asStrOrNull(r['description']),
            onTap: () async {
              await push(context, GroupDeletionReviewScreen(reviewId: asInt(r['id'])));
              if (mounted) _reload();
            },
          );
        },
      ),
    );
  }
}

/// Revisión de un grupo: su equipo, su contenido y la decisión final.
class GroupDeletionReviewScreen extends StatefulWidget {
  const GroupDeletionReviewScreen({super.key, required this.reviewId});
  final int reviewId;

  @override
  State<GroupDeletionReviewScreen> createState() => _GroupDeletionReviewScreenState();
}

class _GroupDeletionReviewScreenState extends State<GroupDeletionReviewScreen> {
  Json? _data;
  Object? _error;
  final _messages = <Json>[];
  int? _before;
  bool _mediaOnly = false;
  bool _loadingMessages = false;
  Object? _messagesError;
  int _generation = 0;
  final _files = _ReviewFiles();

  String get _base => 'admin/group-deletions/${widget.reviewId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _files.clear();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await api.get(_base);
      if (!mounted) return;
      setState(() {
        _data = res.map;
        _error = null;
      });
      if (asStr(res.map['status']) == 'pending') await _loadMessages(reset: true);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadMessages({bool reset = false}) async {
    if (_loadingMessages && !reset) return;
    final gen = ++_generation;
    setState(() {
      _loadingMessages = true;
      _messagesError = null;
      if (reset) {
        _messages.clear();
        _before = null;
      }
    });
    try {
      final res = await api.get('$_base/messages', {
        if (!reset && _before != null) 'before': _before,
        if (_mediaOnly) 'media': 1,
      });
      if (!mounted || gen != _generation) return;
      setState(() {
        _messages.addAll(res.list);
        _before = asIntOrNull(res.meta['before']);
        _loadingMessages = false;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _messagesError = e;
        _loadingMessages = false;
      });
    }
  }

  Future<void> _decide(List<Json> staff) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DecisionSheet(reviewId: widget.reviewId, title: _title(_data!), staff: staff),
    );
    if (done == true && mounted) Navigator.of(context).pop(true);
  }

  Widget _stat(String label, int value, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(color: Tx.surface2, borderRadius: BorderRadius.circular(Tx.radiusMd)),
        child: Column(children: [
          Icon(icon, size: 18, color: Tx.accent),
          const SizedBox(height: 6),
          Text(compact(value), style: Tx.display(18)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(11.5, color: Tx.muted)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      return Scaffold(
        appBar: GlassBar(title: tr('Revisión del grupo')),
        body: _error != null ? ErrorState(error: _error!, onRetry: _load) : const Loading(),
      );
    }
    final pending = asStr(data['status']) == 'pending';
    final staff = asList(data['staff'], (j) => j);
    final counts = asMap(data['counts']);
    final description = asStr(data['description']);
    final cover = asStrOrNull(data['cover_url']);

    return Scaffold(
      appBar: GlassBar(title: tr('Revisión del grupo')),
      bottomNavigationBar: pending
          ? SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: GradientButton(label: tr('Tomar decisión'), icon: CupertinoIcons.checkmark_shield, height: 48, onPressed: () => _decide(staff)),
              ),
            )
          : null,
      body: TxRefresh(
        onRefresh: _load,
        child: CustomScrollView(slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverList.list(children: [
              if (cover != null) ...[
                GestureDetector(
                  onTap: () => pushFade(context, MediaViewer(media: [Media(type: 'image', url: cover)], allowSave: false)),
                  child: NetImage(cover, height: 120, width: double.infinity, radius: Tx.radiusMd),
                ),
                const SizedBox(height: 10),
              ],
              Panel(
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _GroupAvatar(data, size: 56),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      TxEmojiText(_title(data), maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.display(19)),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        TxEmojiText(description, style: Tx.body(13.5, color: Tx.muted)),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        [
                          tr('Solicitado: {date}', {'date': fullDate(asDate(data['created_at']))}),
                          if (asBool(data['e2ee'])) tr('Cifrado'),
                        ].join(' · '),
                        style: Tx.body(12, color: Tx.subtle),
                      ),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 10),
              if (pending)
                Row(children: [
                  _stat(tr('Miembros'), asInt(data['members_count']), CupertinoIcons.person_2),
                  const SizedBox(width: 8),
                  _stat(tr('Mensajes'), asInt(counts['messages']), CupertinoIcons.chat_bubble_2),
                  const SizedBox(width: 8),
                  _stat(tr('Archivos'), asInt(counts['media']), CupertinoIcons.photo),
                ])
              else
                _ResolvedCard(data),
              SectionTitle(tr('Equipo del grupo'), padding: const EdgeInsets.fromLTRB(2, 22, 2, 10)),
              for (final s in staff)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Panel(
                    padding: const EdgeInsets.all(12),
                    onTap: () => push(context, AdminUserScreen(userId: asInt(s['id']))),
                    child: Row(children: [
                      Avatar(user: User.fromJson(s), size: 40),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          TxEmojiText(asStr(s['display_name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(14.5, weight: FontWeight.w600)),
                          Text('@${asStr(s['username'])} · ${groupRoleLabel(asStr(s['group_role']))}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.muted)),
                          if (pending && !asBool(s['can_act']))
                            Text(tr('No puedes sancionar esta cuenta'), style: Tx.body(12, color: Tx.warning)),
                        ]),
                      ),
                      Icon(CupertinoIcons.chevron_right, size: 16, color: Tx.subtle),
                    ]),
                  ),
                ),
              if (pending) ...[
                SectionTitle(tr('Contenido del grupo'), padding: const EdgeInsets.fromLTRB(2, 14, 2, 10)),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  PillChip(label: tr('Todo'), selected: !_mediaOnly, onTap: () {
                    if (!_mediaOnly) return;
                    _mediaOnly = false;
                    _loadMessages(reset: true);
                  }),
                  PillChip(label: tr('Solo archivos'), selected: _mediaOnly, onTap: () {
                    if (_mediaOnly) return;
                    _mediaOnly = true;
                    _loadMessages(reset: true);
                  }),
                ]),
                const SizedBox(height: 12),
              ],
            ]),
          ),
          if (pending) ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.builder(
                itemCount: _messages.length,
                itemBuilder: (context, i) => _ReviewMessage(key: ValueKey(asInt(_messages[i]['id'])), message: _messages[i], files: _files),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                child: _loadingMessages
                    ? const Loading(padding: 20)
                    : _messagesError != null
                        ? ErrorState(error: _messagesError!, onRetry: () => _loadMessages(reset: _messages.isEmpty))
                        : _before != null
                            ? SoftButton(label: tr('Ver mensajes anteriores'), expand: true, onPressed: _loadMessages)
                            : _messages.isEmpty
                                ? Text(tr('Este grupo no tiene contenido.'), style: Tx.body(13, color: Tx.muted))
                                : const SizedBox.shrink(),
              ),
            ),
          ] else
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ]),
      ),
    );
  }
}

class _ResolvedCard extends StatelessWidget {
  const _ResolvedCard(this.data);
  final Json data;

  @override
  Widget build(BuildContext context) {
    final decision = asStr(data['decision']);
    final color = _decisionColor(decision);
    final category = asStrOrNull(data['category']);
    final reason = asStrOrNull(data['reason']);
    final parts = data['parts'] is List ? (data['parts'] as List).map((e) => '$e').toList() : const <String>[];
    final sanctioned = asList(data['sanctioned'], (j) => j);
    final reviewer = asStrOrNull(data['reviewer_username']);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Tx.alpha(color, .1),
        borderRadius: BorderRadius.circular(Tx.radiusMd),
        border: Border.all(color: Tx.alpha(color, .35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_decisionLabel(decision), style: Tx.body(15, weight: FontWeight.w700, color: color)),
        if (category != null) Text(tr(_categories[category] ?? category), style: Tx.body(13.5, weight: FontWeight.w600)),
        if (reason != null) ...[const SizedBox(height: 4), TxEmojiText(reason, style: Tx.body(13.5))],
        if (parts.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(parts.map((p) => tr(_parts[p] ?? p)).join(' · '), style: Tx.body(12.5, color: Tx.muted)),
        ],
        if (sanctioned.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(sanctioned.map((s) => '@${asStr(s['username'])}').join(', '), style: Tx.body(12.5, color: Tx.muted)),
        ],
        const SizedBox(height: 6),
        Text([if (reviewer != null) '@$reviewer', fullDate(asDate(data['reviewed_at']))].join(' · '), style: Tx.body(12, color: Tx.subtle)),
      ]),
    );
  }
}

/// Archivos protegidos descargados para la revisión; se borran al salir.
class _ReviewFiles {
  final _files = <int, Future<File>>{};
  bool _closed = false;

  Future<File> get(int id, Json media) => _files[id] ??= _download(id, media).catchError((Object e) {
        _files.remove(id);
        throw e;
      });

  Future<File> _download(int id, Json media) async {
    final dir = await getTemporaryDirectory();
    final mime = asStr(media['mime']);
    final ext = switch (mime) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/gif' => 'gif',
      'image/webp' => 'webp',
      'video/quicktime' => 'mov',
      'video/webm' => 'webm',
      'audio/mpeg' => 'mp3',
      'audio/wav' || 'audio/x-wav' => 'wav',
      'audio/webm' => 'webm',
      _ when mime.startsWith('audio/') => 'm4a',
      _ when mime.startsWith('video/') => 'mp4',
      _ => 'bin',
    };
    final file = File('${dir.path}/trevix_review_$id.$ext');
    await api.download(asStr(media['url']), file.path);
    if (_closed) {
      _delete(file);
      throw StateError('closed');
    }
    return file;
  }

  static void _delete(File f) {
    f.delete().catchError((_) => f);
  }

  void clear() {
    _closed = true;
    for (final f in _files.values) {
      f.then(_delete, onError: (_) {});
    }
    _files.clear();
  }
}

class _ReviewMessage extends StatelessWidget {
  const _ReviewMessage({super.key, required this.message, required this.files});
  final Json message;
  final _ReviewFiles files;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final sender = m['sender'] is Map ? User.fromJson(asMap(m['sender'])) : null;
    final body = asStr(m['body']).trim();
    final media = m['media'] is Map ? asMap(m['media']) : null;
    final gif = asStrOrNull(m['gif_url']);
    final location = asStrOrNull(m['location']);
    final poll = m['poll'] is Map ? asMap(m['poll']) : null;
    final post = asIntOrNull(m['shared_post_id']);
    final locked = asBool(m['locked']);
    final empty = body.isEmpty && media == null && gif == null && location == null && poll == null && post == null;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Tx.surface1, borderRadius: BorderRadius.circular(Tx.radiusMd), border: Border.all(color: Tx.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (sender != null) ...[
            Avatar(user: sender, size: 24, onTap: () => openProfile(context, sender.username)),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(sender != null ? '@${sender.username}' : tr('Cuenta eliminada'), maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.muted)),
          ),
          Text(timeAgo(asDate(m['created_at'])), style: Tx.body(11.5, color: Tx.subtle)),
        ]),
        const SizedBox(height: 8),
        if (locked)
          Row(children: [
            Icon(CupertinoIcons.lock_fill, size: 14, color: Tx.subtle),
            const SizedBox(width: 6),
            Expanded(child: Text(asBool(m['view_once']) ? tr('Archivo de visualización única') : tr('Mensaje cifrado'), style: Tx.body(13.5, color: Tx.subtle))),
          ])
        else ...[
          if (media != null) _ReviewMedia(id: asInt(m['id']), media: media, files: files),
          if (gif != null) NetImage(gif, width: 140, height: 140, radius: Tx.radiusSm, fit: BoxFit.contain),
          if (body.isNotEmpty) ...[
            if (media != null || gif != null) const SizedBox(height: 8),
            TxEmojiText(body, style: Tx.body(14, height: 1.35)),
          ],
          if (poll != null) ...[
            TxEmojiText(asStr(poll['q']), style: Tx.body(14, weight: FontWeight.w600)),
            if (poll['opts'] is List)
              for (final o in poll['opts'] as List) Text('• $o', style: Tx.body(13, color: Tx.muted)),
          ],
          if (location != null) Text('📍 $location', style: Tx.body(13.5, color: Tx.muted)),
          if (post != null && post > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SoftButton(label: tr('Ver publicación'), icon: CupertinoIcons.doc_text, height: 34, onPressed: () => openPostOrReel(context, post)),
            ),
          if (empty) Text(tr('Mensaje sin texto'), style: Tx.body(13.5, color: Tx.subtle)),
        ],
      ]),
    );
  }
}

class _ReviewMedia extends StatefulWidget {
  const _ReviewMedia({required this.id, required this.media, required this.files});
  final int id;
  final Json media;
  final _ReviewFiles files;

  @override
  State<_ReviewMedia> createState() => _ReviewMediaState();
}

class _ReviewMediaState extends State<_ReviewMedia> {
  Future<File>? _file;
  bool _opening = false;

  Json get _m => widget.media;
  bool get _auth => asBool(_m['auth']);
  String get _kind => asStr(_m['kind']);

  @override
  void initState() {
    super.initState();
    if (_auth && _kind == 'image') _file = widget.files.get(widget.id, _m);
  }

  Future<void> _play() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final file = _auth ? await widget.files.get(widget.id, _m) : null;
      if (!mounted) return;
      push(context, _ReviewPlayer(url: asStr(_m['url']), file: file, audio: _kind == 'audio'));
    } catch (e) {
      if (mounted) toastError(context, e);
    }
    if (mounted) setState(() => _opening = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_kind == 'image') {
      if (!_auth) {
        final url = asStr(_m['url']);
        return GestureDetector(
          onTap: () => pushFade(context, MediaViewer(media: [Media(type: 'image', url: url)], allowSave: false)),
          child: NetImage(url, height: 200, width: double.infinity, radius: Tx.radiusSm),
        );
      }
      return FutureBuilder<File>(
        future: _file,
        builder: (context, snap) {
          if (snap.hasError) {
            return SoftButton(
              label: tr('Reintentar'),
              icon: CupertinoIcons.arrow_clockwise,
              height: 34,
              onPressed: () => setState(() => _file = widget.files.get(widget.id, _m)),
            );
          }
          final file = snap.data;
          if (file == null) {
            return Container(
              height: 200,
              decoration: BoxDecoration(color: Tx.surface3, borderRadius: BorderRadius.circular(Tx.radiusSm)),
              child: const Center(child: CupertinoActivityIndicator()),
            );
          }
          return GestureDetector(
            onTap: () => pushFade(context, MediaViewer.file(file)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Tx.radiusSm),
              child: Image.file(file, height: 200, width: double.infinity, fit: BoxFit.cover, cacheWidth: 800,
                  errorBuilder: (_, __, ___) => Text(tr('No se pudo abrir el archivo.'), style: Tx.body(13, color: Tx.subtle))),
            ),
          );
        },
      );
    }
    if (_kind == 'video' || _kind == 'audio') {
      final poster = asStrOrNull(_m['poster_url']);
      final button = SoftButton(
        label: _kind == 'video' ? tr('Reproducir video') : tr('Escuchar nota de voz'),
        icon: _kind == 'video' ? CupertinoIcons.play_fill : CupertinoIcons.waveform,
        height: 36,
        loading: _opening,
        onPressed: _play,
      );
      if (poster == null) return button;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(onTap: _play, child: NetImage(poster, height: 160, width: double.infinity, radius: Tx.radiusSm)),
        const SizedBox(height: 8),
        button,
      ]);
    }
    return Text(tr('Archivo: {type}', {'type': asStr(_m['mime'])}), style: Tx.body(13.5, color: Tx.muted));
  }
}

class _ReviewPlayer extends StatefulWidget {
  const _ReviewPlayer({required this.url, this.file, required this.audio});
  final String url;
  final File? file;
  final bool audio;

  @override
  State<_ReviewPlayer> createState() => _ReviewPlayerState();
}

class _ReviewPlayerState extends State<_ReviewPlayer> {
  late final VideoPlayerController _c =
      widget.file != null ? VideoPlayerController.file(widget.file!) : VideoPlayerController.networkUrl(Uri.parse(widget.url));
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(_tick);
    _c.initialize().then((_) {
      if (mounted) _c.play();
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_tick);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _c.value;
    return TxDark.scope(
      context,
      Scaffold(
        backgroundColor: TxDark.bg,
        appBar: AppBar(
          backgroundColor: TxDark.bg,
          foregroundColor: TxDark.text,
          title: Text(widget.audio ? tr('Nota de voz') : tr('Video'), style: TxDark.display(17)),
        ),
        body: _failed || v.hasError
            ? Center(child: Text(tr('No se pudo abrir el archivo.'), style: TxDark.body(14, color: TxDark.muted)))
            : !v.isInitialized
                ? const Center(child: CupertinoActivityIndicator(color: Colors.white))
                : SafeArea(
                    top: false,
                    child: Column(children: [
                      Expanded(
                        child: Center(
                          child: widget.audio
                              ? const Icon(CupertinoIcons.waveform, size: 72, color: Colors.white70)
                              : AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(_c)),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: VideoProgressIndicator(_c, allowScrubbing: true, padding: const EdgeInsets.symmetric(vertical: 12)),
                      ),
                      IconButton(
                        iconSize: 40,
                        color: Colors.white,
                        icon: Icon(v.isPlaying ? CupertinoIcons.pause_circle_fill : CupertinoIcons.play_circle_fill),
                        onPressed: () {
                          if (v.isPlaying) {
                            _c.pause();
                          } else {
                            if (v.position >= v.duration) _c.seekTo(Duration.zero);
                            _c.play();
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                    ]),
                  ),
      ),
    );
  }
}

class _DecisionSheet extends StatefulWidget {
  const _DecisionSheet({required this.reviewId, required this.title, required this.staff});
  final int reviewId;
  final String title;
  final List<Json> staff;

  @override
  State<_DecisionSheet> createState() => _DecisionSheetState();
}

class _DecisionSheetState extends State<_DecisionSheet> {
  String _decision = 'clean';
  String? _category;
  final _selected = <String>{};
  bool _touchedParts = false;
  String _unit = 'days';
  final _amount = TextEditingController(text: '7');
  final _reason = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _pickCategory(String c) {
    setState(() {
      _category = c;
      if (!_touchedParts) {
        _selected
          ..clear()
          ..addAll(_suggested[c] ?? const {});
      }
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final reason = _reason.text.trim();
    final amount = int.tryParse(_amount.text.trim());
    final body = <String, dynamic>{'decision': _decision};
    if (_decision != 'clean') {
      String? error;
      if (_category == null) {
        error = tr('Elige qué norma incumple el grupo.');
      } else if (reason.length < 5) {
        error = tr('Escribe el motivo (al menos 5 caracteres).');
      } else if (_decision == 'restrict') {
        final hours = (amount ?? 0) * (_unit == 'days' ? 24 : 1);
        if (_selected.isEmpty) {
          error = tr('Elige al menos una restricción.');
        } else if (hours < 1 || hours > 24 * 365) {
          error = tr('Elige una duración entre 1 hora y 365 días.');
        }
        body['parts'] = _selected.toList();
        body['hours'] = hours;
      } else if (_decision == 'suspend') {
        if (amount == null || amount < 0 || amount > 3650) error = tr('Duración no válida.');
        body['days'] = amount;
      }
      if (error != null) {
        toast(context, error, error: true);
        return;
      }
      body['category'] = _category;
      body['reason'] = reason;
    }
    final count = widget.staff.where((s) => asBool(s['can_act'])).length;
    final ok = await confirm(
      context,
      _decisionLabel(_decision),
      _decision == 'clean'
          ? tr('«{group}» y todo su contenido se eliminarán por completo. Nadie recibirá sanciones.', {'group': widget.title})
          : tr('Se aplicará esta sanción a {n} cuentas del equipo del grupo y «{group}» se eliminará por completo.', {'n': count, 'group': widget.title}),
      action: tr('Confirmar'),
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await api.post('admin/group-deletions/${widget.reviewId}/resolve', body);
      if (!mounted) return;
      toast(context, asStr(res.map['message'], tr('Listo.')));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      toastError(context, e);
    }
  }

  Widget _option(String value, String subtitle, IconData icon) {
    final on = _decision == value;
    final color = _decisionColor(value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: _busy ? null : () => setState(() => _decision = value),
        child: AnimatedContainer(
          duration: Appearance.instance.reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: on ? Tx.alpha(color, .12) : Tx.surface2,
            borderRadius: BorderRadius.circular(Tx.radiusMd),
            border: Border.all(color: on ? color : Tx.border),
          ),
          child: Row(children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_decisionLabel(value), style: Tx.body(14.5, weight: FontWeight.w600)),
                Text(subtitle, style: Tx.body(12.5, color: Tx.muted)),
              ]),
            ),
            Icon(on ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle, size: 20, color: on ? color : Tx.subtle),
          ]),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Text(text, style: Tx.body(13, weight: FontWeight.w600)),
      );

  @override
  Widget build(BuildContext context) {
    final sanction = _decision != 'clean';
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
      child: SheetFrame(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Decisión sobre el grupo'), style: Tx.display(20)),
            const SizedBox(height: 12),
            _option('clean', tr('El grupo cumple las normas'), CupertinoIcons.checkmark_shield_fill),
            _option('restrict', tr('Bloquea funciones concretas y muestra una advertencia'), CupertinoIcons.lock_fill),
            _option('suspend', tr('Problema grave: suspende las cuentas'), CupertinoIcons.nosign),
            _option('delete', tr('Problema muy grave: elimina las cuentas'), CupertinoIcons.person_crop_circle_badge_xmark),
            if (sanction) ...[
              _label(tr('Norma incumplida')),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in _categories.entries) PillChip(label: tr(e.value), selected: _category == e.key, onTap: () => _pickCategory(e.key)),
              ]),
              if (_decision == 'restrict') ...[
                _label(tr('Qué no podrán hacer')),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in _parts.entries)
                    PillChip(
                      label: tr(e.value),
                      selected: _selected.contains(e.key),
                      onTap: () => setState(() {
                        _touchedParts = true;
                        if (!_selected.remove(e.key)) _selected.add(e.key);
                      }),
                    ),
                ]),
                _label(tr('Duración')),
                Row(children: [
                  Expanded(child: TextField(controller: _amount, keyboardType: TextInputType.number, style: Tx.body(15), decoration: fieldDecoration(tr('Cantidad')))),
                  const SizedBox(width: 10),
                  PillChip(label: tr('Horas'), selected: _unit == 'hours', onTap: () => setState(() => _unit = 'hours')),
                  const SizedBox(width: 6),
                  PillChip(label: tr('Días'), selected: _unit == 'days', onTap: () => setState(() => _unit = 'days')),
                ]),
              ],
              if (_decision == 'suspend') ...[
                _label(tr('Duración')),
                TextField(controller: _amount, keyboardType: TextInputType.number, style: Tx.body(15), decoration: fieldDecoration(tr('Días (ej. 7) o 0 = indefinida'))),
              ],
              _label(tr('Nota de advertencia')),
              TextField(
                controller: _reason,
                maxLength: 180,
                minLines: 2,
                maxLines: 4,
                style: Tx.body(15),
                decoration: fieldDecoration(tr('Explica por qué se aplica la sanción')),
              ),
            ],
            const SizedBox(height: 16),
            GradientButton(label: tr('Eliminar grupo'), loading: _busy, height: 48, onPressed: _submit),
          ]),
        ),
      ),
    );
  }
}
