import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/chat_media.dart';
import '../../core/e2ee.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/gif_picker.dart' show GifView;
import '../../widgets/link_preview.dart';
import '../../widgets/media.dart';
import 'chat_video.dart' show ChatVideoCover, chatVideoSeconds;
import 'chat_video_viewer.dart';

final _linkPattern = RegExp(r'''((?:https?://|www\.)[^\s<>"'«»]+[^\s<>"'«».,;:!?)\]}])''', caseSensitive: false);

enum SharedKind {
  all('Todo', CupertinoIcons.square_grid_2x2, ''),
  photo('Fotos', CupertinoIcons.photo, 'Aquí aparecerán las fotos que se envíen en el chat.'),
  video('Videos', CupertinoIcons.videocam, 'Aquí aparecerán los videos que se envíen en el chat.'),
  gif('GIF y stickers', CupertinoIcons.smiley, 'Aquí aparecerán los GIF y stickers que se envíen en el chat.'),
  audio('Audios', CupertinoIcons.mic, 'Aquí aparecerán las notas de voz que se envíen en el chat.'),
  link('Enlaces', CupertinoIcons.link, 'Aquí aparecerán los enlaces que se envíen en el chat.'),
  post('Publicaciones', CupertinoIcons.square_stack, 'Aquí aparecerán las publicaciones compartidas en el chat.'),
  poll('Encuestas', CupertinoIcons.chart_bar, 'Aquí aparecerán las encuestas del chat.'),
  location('Ubicaciones', CupertinoIcons.location, 'Aquí aparecerán las ubicaciones compartidas en el chat.');

  const SharedKind(this.label, this.icon, this.empty);

  final String label;
  final IconData icon;
  final String empty;

  bool get grid => this == photo || this == video || this == gif;
}

class SharedEntry {
  const SharedEntry(this.kind, this.message, [this.url]);

  final SharedKind kind;
  final Message message;
  final String? url;

  DateTime? get at => message.createdAt;

  String get key => '${message.id}:${kind.name}:${url ?? ''}';

  /// Clasifica un mensaje (ya descifrado si estaba cifrado).
  static List<SharedEntry> of(Message m) {
    if (m.deleted || m.isSystem || m.viewOnce != null || m.expired) return const [];
    final p = m.payload;
    if (m.encrypted && p == null) return const [];
    final type = p?.type;
    final out = <SharedEntry>[];
    void add(SharedKind k, [String? url]) => out.add(SharedEntry(k, m, url));
    if (!m.mediaCleared) {
      if (m.hasVideo) {
        add(SharedKind.video);
      } else if (m.imageUrl != null || (type == 'image' && m.file != null)) {
        add(SharedKind.photo);
      } else if (m.voice != null || (type == 'voice' && m.file != null)) {
        add(SharedKind.audio);
      }
    }
    if (m.gif != null || (type == 'gif' && asStr(p?.gif?['url']).isNotEmpty)) add(SharedKind.gif);
    if (m.sharedCard != null) add(SharedKind.post);
    if (m.poll != null) add(SharedKind.poll);
    if (m.location != null || (type == 'location' && p?.location != null)) add(SharedKind.location);
    final text = type == 'voice' ? '' : m.text;
    if (text.contains('://') || text.toLowerCase().contains('www.')) {
      final seen = <String>{};
      for (final match in _linkPattern.allMatches(text)) {
        var url = match.group(1)!;
        if (url.toLowerCase().startsWith('www.')) url = 'https://$url';
        if (seen.add(url)) add(SharedKind.link, url);
      }
    }
    return out;
  }
}

/// Contenido del chat clasificado por tipo y agrupado por mes. Tocar un elemento que no se puede abrir aquí
/// vuelve al chat en ese mensaje (devuelve su id).
class SharedContentScreen extends StatefulWidget {
  const SharedContentScreen({super.key, required this.conversation, this.onBackToChat, this.preview});

  final Conversation conversation;

  /// Cierra también la información del chat.
  final VoidCallback? onBackToChat;

  /// Mensajes fijos para las vistas previas.
  final List<Message>? preview;

  @override
  State<SharedContentScreen> createState() => _SharedContentScreenState();
}

class _SharedContentScreenState extends State<SharedContentScreen> {
  /// Mensajes revisados de una vez antes de pedir permiso para seguir.
  static const _batch = 600;

  SharedKind _kind = SharedKind.all;
  final List<SharedEntry> _entries = [];
  final List<Message> _videos = [];
  final Set<int> _missingEpochs = {};
  Map<String, dynamic>? _next;
  bool _loading = false;
  bool _loaded = false;
  Object? _error;

  int get _id => widget.conversation.id;

  @override
  void initState() {
    super.initState();
    final preview = widget.preview;
    if (preview != null) {
      _loaded = true;
      _add(preview);
    } else {
      _load();
    }
  }

  void _add(List<Message> list) {
    for (final m in list) {
      if (m.hasVideo) _videos.add(m);
      _entries.addAll(SharedEntry.of(m));
    }
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      var scanned = 0;
      var found = 0;
      do {
        final res = await api.get('conversations/$_id/shared', {'type': 'all', ...?_next});
        final list = res.list.map(Message.fromJson).toList();
        for (final m in list) {
          final c = m.cipher;
          if (c == null || m.payload != null || !e2ee.ready || _missingEpochs.contains(c.epoch)) continue;
          m.payload = await e2ee.open(_id, m.id, c.epoch, m.senderId ?? 0, c.ciphertext);
          if (m.payload == null) _missingEpochs.add(c.epoch);
        }
        if (!mounted) return;
        final before = _entries.length;
        setState(() {
          _add(list);
          _next = res.next;
          _loaded = true;
        });
        found += _entries.length - before;
        scanned += list.length;
        if (list.isEmpty) break;
      } while (mounted && _next != null && (scanned < _batch || found < 30) && scanned < 2000);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
    if (mounted) setState(() => _loading = false);
  }

  List<SharedEntry> _of(SharedKind k) => k == SharedKind.all ? _entries : _entries.where((e) => e.kind == k).toList();

  String _count(int n) => '$n${_next != null ? '+' : ''}';

  String _who(Message m) {
    final c = widget.conversation;
    return m.isMine ? tr('Tú') : (c.isGroup ? (m.sender?.displayName ?? tr('Alguien')) : c.title);
  }

  void _jump(Message m) => Navigator.of(context).pop(m.id);

  Future<void> _openVideo(Message m, Rect? origin) async {
    final c = widget.conversation;
    final host = ChatVideoHost.of(_id) ?? ChatVideoHost(nameOf: _who, allowSave: !c.isGroup || (c.group?.canShareOut ?? true));
    final gallery = ChatVideoGallery(_videos, m, olderThan: asIntOrNull(_next?['before']));
    final jump = await openChatVideos(
      context,
      gallery: gallery,
      host: host,
      origin: origin,
      onLeave: () {
        if (mounted) Navigator.of(context).pop();
        widget.onBackToChat?.call();
      },
    );
    if (!mounted) return;
    if (jump != null) {
      Navigator.of(context).pop(jump);
      return;
    }
    setState(() {});
  }

  Widget _tile(SharedEntry e) {
    final m = e.message;
    return Builder(
      key: ValueKey(e.key),
      builder: (tile) {
        Widget child;
        VoidCallback onTap = () => _jump(m);
        switch (e.kind) {
          case SharedKind.video:
            final seconds = chatVideoSeconds(m);
            child = Stack(fit: StackFit.expand, children: [
              ChatVideoCover(message: m),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xAA000000)]),
                  ),
                  child: Row(children: [
                    const Icon(CupertinoIcons.videocam_fill, size: 13, color: Colors.white),
                    const SizedBox(width: 4),
                    if (seconds > 0) Text(clock(seconds), style: TxDark.body(11, weight: FontWeight.w600, color: Colors.white)),
                  ]),
                ),
              ),
            ]);
            onTap = () {
              final box = tile.findRenderObject();
              _openVideo(m, box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null);
            };
          case SharedKind.photo:
            if (m.imageUrl != null) {
              child = NetImage(m.imageUrl);
              onTap = () => pushFade(context, MediaViewer(media: [Media(type: 'image', url: m.imageUrl!)]));
            } else {
              child = _SecureThumb(message: m);
              onTap = () async {
                try {
                  final file = await ChatMedia.load(m);
                  if (mounted) pushFade(context, MediaViewer.file(file));
                } catch (err) {
                  if (mounted) toastError(context, err);
                }
              };
            }
          default:
            final g = m.payload?.gif;
            final gif = m.gif ?? Gif.fromJson({'id': g?['id'], 'kind': g?['kind'], 'url': g?['url'], 'width': g?['w'], 'height': g?['h'], 'title': g?['title']});
            child = Container(
              color: Tx.surface2,
              child: gif.isSticker
                  ? Padding(padding: const EdgeInsets.all(8), child: FittedBox(child: GifView(gif: gif)))
                  : NetImage(gif.url),
            );
        }
        return GestureDetector(
          onTap: onTap,
          onLongPress: () => _jump(m),
          child: ClipRRect(borderRadius: BorderRadius.circular(Tx.radiusSm), child: child),
        );
      },
    );
  }

  Widget _row(SharedEntry e) {
    final m = e.message;
    switch (e.kind) {
      case SharedKind.link:
        return _LinkRow(key: ValueKey(e.key), url: e.url!, meta: _meta(m), onOpen: () => openInApp(context, e.url!), onJump: () => _jump(m));
      case SharedKind.audio:
        final seconds = m.voice?.duration ?? m.payload?.duration ?? 0;
        return _Row(
          key: ValueKey(e.key),
          leading: _badge(CupertinoIcons.mic_fill),
          title: tr('Nota de voz'),
          subtitle: _meta(m),
          trailing: Text(clock(seconds), style: Tx.body(13, weight: FontWeight.w600, color: Tx.text)),
          onTap: () => _jump(m),
          onLongPress: () => _jump(m),
        );
      case SharedKind.post:
        final post = m.sharedCard!;
        final author = post.user?.displayName ?? tr('Publicación');
        final thumb = post.isAdult ? null : post.thumbUrl;
        return _Row(
          key: ValueKey(e.key),
          leading: thumb != null
              ? NetImage(thumb, width: 52, height: 52, radius: Tx.radiusSm)
              : _badge(post.isReel ? CupertinoIcons.play_rectangle_fill : CupertinoIcons.doc_text_fill),
          title: post.available ? author : tr('Publicación no disponible'),
          subtitle: post.body.isNotEmpty ? post.body : (post.isReel ? tr('Reel') : _meta(m)),
          onTap: post.available ? () => openPostOrReel(context, post.id) : () => _jump(m),
          onLongPress: () => _jump(m),
        );
      case SharedKind.poll:
        final poll = m.poll!;
        return _Row(
          key: ValueKey(e.key),
          leading: _badge(CupertinoIcons.chart_bar_alt_fill),
          title: poll.question,
          subtitle: '${plural(poll.total, 'voto', 'votos')} · ${_meta(m)}',
          onTap: () => _jump(m),
          onLongPress: () => _jump(m),
        );
      case SharedKind.location:
        final loc = m.location ?? MessageLocation.maybe(m.payload?.location);
        final name = (loc?.name ?? '').isNotEmpty
            ? loc!.name!
            : loc == null
                ? tr('Ubicación')
                : '${loc.lat.toStringAsFixed(4)}, ${loc.lng.toStringAsFixed(4)}';
        return _Row(
          key: ValueKey(e.key),
          leading: _badge(CupertinoIcons.location_solid),
          title: name,
          subtitle: _meta(m),
          onTap: () => _jump(m),
          onLongPress: () => _jump(m),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  String _meta(Message m) => '${_who(m)} · ${timeAgo(m.createdAt)}';

  Widget _badge(IconData icon) => Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(gradient: Tx.brandSoft, borderRadius: BorderRadius.circular(Tx.radiusMd)),
        child: Icon(icon, color: Tx.accent, size: 23),
      );

  List<Widget> _monthSlivers(List<SharedEntry> items) {
    final sections = <int, List<SharedEntry>>{};
    for (final e in items) {
      final d = e.at;
      sections.putIfAbsent(d == null ? 0 : d.year * 100 + d.month, () => []).add(e);
    }
    final out = <Widget>[];
    for (final section in sections.values) {
      final d = section.first.at;
      final title = monthYear(d ?? DateTime.now());
      out.add(SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Row(children: [
            Expanded(child: Text(title.isEmpty ? title : title[0].toUpperCase() + title.substring(1), style: Tx.display(16))),
            Text(plural(section.length, 'elemento', 'elementos'), style: Tx.body(12.5, color: Tx.subtle)),
          ]),
        ),
      ));
      final media = section.where((e) => e.kind.grid).toList();
      final rest = section.where((e) => !e.kind.grid).toList();
      if (media.isNotEmpty) {
        out.add(SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 5, crossAxisSpacing: 5),
            itemCount: media.length,
            itemBuilder: (_, i) => _tile(media[i]),
          ),
        ));
      }
      if (rest.isNotEmpty) {
        out.add(SliverPadding(
          padding: EdgeInsets.fromLTRB(12, media.isNotEmpty ? 10 : 0, 12, 0),
          sliver: SliverList.builder(itemCount: rest.length, itemBuilder: (_, i) => _row(rest[i])),
        ));
      }
    }
    return out;
  }

  Widget _overview() {
    final kinds = [for (final k in SharedKind.values) if (k != SharedKind.all && _of(k).isNotEmpty) k];
    if (kinds.length < 2) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      final width = (box.maxWidth - 24 - 8) / 2;
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in kinds)
            SizedBox(
              width: width,
              child: Material(
                color: Tx.surface2,
                borderRadius: BorderRadius.circular(Tx.radiusMd),
                child: InkWell(
                  borderRadius: BorderRadius.circular(Tx.radiusMd),
                  onTap: () => setState(() => _kind = k),
                  child: Padding(
                    padding: const EdgeInsets.all(11),
                    child: Row(children: [
                      Icon(k.icon, size: 19, color: Tx.accent),
                      const SizedBox(width: 8),
                      Expanded(child: Text(tr(k.label), maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(13, weight: FontWeight.w600))),
                      const SizedBox(width: 4),
                      Text(_count(_of(k).length), style: Tx.body(12.5, color: Tx.muted)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      );
    });
  }

  Widget _footer() {
    if (_loading) return const Padding(padding: EdgeInsets.all(20), child: CupertinoActivityIndicator());
    if (_error != null) {
      return Padding(padding: const EdgeInsets.all(16), child: Center(child: SoftButton(label: tr('Reintentar'), onPressed: _load)));
    }
    if (_next != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(child: SoftButton(label: tr('Buscar contenido más antiguo'), icon: CupertinoIcons.clock, onPressed: _load)),
      );
    }
    return const SizedBox(height: 16);
  }

  @override
  Widget build(BuildContext context) {
    final items = _of(_kind);
    Widget body;
    if (!_loaded && _error != null) {
      body = ErrorState(error: _error!, onRetry: _load);
    } else if (!_loaded || (items.isEmpty && _loading)) {
      body = const Loading();
    } else if (items.isEmpty) {
      body = Column(children: [
        Expanded(
          child: EmptyState(
            icon: _kind.icon,
            title: _kind == SharedKind.all ? tr('Sin contenido') : tr('Nada por aquí'),
            message: _kind == SharedKind.all ? tr('Aquí aparecerán las fotos, videos, audios y enlaces del chat.') : tr(_kind.empty),
          ),
        ),
        SafeArea(top: false, child: _footer()),
      ]);
    } else {
      body = CustomScrollView(
        key: ValueKey(_kind),
        slivers: [
          if (_kind == SharedKind.all) SliverToBoxAdapter(child: _overview()),
          ..._monthSlivers(items),
          SliverSafeArea(top: false, sliver: SliverToBoxAdapter(child: _footer())),
        ],
      );
    }
    return Scaffold(
      appBar: GlassBar(title: tr('Contenido enviado')),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            itemCount: SharedKind.values.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final k = SharedKind.values[i];
              final n = _of(k).length;
              return Center(
                child: PillChip(
                  label: _loaded ? '${tr(k.label)} · ${_count(n)}' : tr(k.label),
                  icon: k.icon,
                  selected: k == _kind,
                  onTap: () => setState(() => _kind = k),
                ),
              );
            },
          ),
        ),
        Expanded(child: body),
      ]),
    );
  }
}

class _SecureThumb extends StatefulWidget {
  const _SecureThumb({required this.message});

  final Message message;

  @override
  State<_SecureThumb> createState() => _SecureThumbState();
}

class _SecureThumbState extends State<_SecureThumb> {
  late Future<File> _file = ChatMedia.load(widget.message);

  @override
  void didUpdateWidget(covariant _SecureThumb old) {
    super.didUpdateWidget(old);
    if (old.message.mediaKey != widget.message.mediaKey) _file = ChatMedia.load(widget.message);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<File>(
        future: _file,
        builder: (_, snap) {
          if (snap.data != null) return Image.file(snap.data!, fit: BoxFit.cover, cacheWidth: 360);
          return Container(
            color: Tx.surface2,
            alignment: Alignment.center,
            child: snap.hasError ? Icon(CupertinoIcons.photo, color: Tx.muted) : const CupertinoActivityIndicator(),
          );
        },
      );
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.leading, required this.title, required this.subtitle, this.trailing, required this.onTap, required this.onLongPress});

  final Widget leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: Tx.surface2,
          borderRadius: BorderRadius.circular(Tx.radiusLg),
          child: InkWell(
            borderRadius: BorderRadius.circular(Tx.radiusLg),
            onTap: onTap,
            onLongPress: onLongPress,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                leading,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(14.5, weight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.muted)),
                  ]),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              ]),
            ),
          ),
        ),
      );
}

class _LinkRow extends StatefulWidget {
  const _LinkRow({super.key, required this.url, required this.meta, required this.onOpen, required this.onJump});

  final String url;
  final String meta;
  final VoidCallback onOpen;
  final VoidCallback onJump;

  @override
  State<_LinkRow> createState() => _LinkRowState();
}

class _LinkRowState extends State<_LinkRow> {
  late final Future<LinkPreviewData?> _data = LinkPreviewCard.load(widget.url);

  @override
  Widget build(BuildContext context) => FutureBuilder<LinkPreviewData?>(
        future: _data,
        builder: (context, snap) {
          final d = snap.data;
          final host = (Uri.tryParse(widget.url)?.host ?? widget.url).replaceFirst(RegExp('^www\\.'), '');
          final site = (d?.site ?? '').isNotEmpty ? d!.site : host;
          final image = d?.image;
          return Padding(padding: const EdgeInsets.only(bottom: 8), child: Material(
            color: Tx.surface2,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(Tx.radiusLg),
            child: InkWell(
              onTap: widget.onOpen,
              onLongPress: widget.onJump,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (image != null) AspectRatio(aspectRatio: 2.2, child: NetImage(image)),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    if (image == null) ...[
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(gradient: Tx.brandSoft, borderRadius: BorderRadius.circular(Tx.radiusMd)),
                        child: snap.connectionState == ConnectionState.waiting
                            ? const CupertinoActivityIndicator(radius: 8)
                            : Icon(CupertinoIcons.link, color: Tx.accent),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(site, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(11.5, weight: FontWeight.w700, color: Tx.accent)),
                        const SizedBox(height: 2),
                        Text((d?.title ?? '').isNotEmpty ? d!.title : widget.url,
                            maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.display(14.5)),
                        if ((d?.description ?? '').isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(d!.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.muted, height: 1.3)),
                        ],
                        const SizedBox(height: 4),
                        Text(widget.meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(11.5, color: Tx.subtle)),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    Icon(CupertinoIcons.arrow_up_right, size: 16, color: Tx.subtle),
                  ]),
                ),
              ]),
            ),
          ));
        },
      );
}
