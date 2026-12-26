import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'common.dart';

/// Datos de la vista previa de un enlace (GET link-preview?url=).
class LinkPreviewData {
  const LinkPreviewData({required this.url, required this.title, required this.description, required this.image, required this.site, required this.domain});

  factory LinkPreviewData.fromJson(Json j) => LinkPreviewData(
        url: asStr(j['url']),
        title: asStr(j['title']),
        description: asStr(j['description']),
        image: asStrOrNull(j['image']),
        site: asStr(j['site']),
        domain: asStr(j['domain']),
      );

  final String url;
  final String title;
  final String description;
  final String? image;
  final String site;
  final String domain;
}

/// Tarjeta con título, descripción e imagen de cualquier enlace (publicaciones y chats). Toca para abrirlo.
class LinkPreviewCard extends StatefulWidget {
  const LinkPreviewCard({super.key, required this.url, this.compact = false, this.onDark = false, this.delay = Duration.zero});

  final String url;

  /// Espera antes de pedirla (mientras se escribe el enlace en el editor).
  final Duration delay;

  /// Versión pequeña para las burbujas del chat.
  final bool compact;

  /// Sobre una burbuja de color (texto claro).
  final bool onDark;

  static final _url = RegExp(r'''((?:https?://|www\.)[^\s<>"'«»]+[^\s<>"'«».,;:!?)\]}])''', caseSensitive: false);
  static final Map<String, LinkPreviewData?> _cache = {};
  static final Map<String, Future<LinkPreviewData?>> _loading = {};

  /// Primer enlace del texto (los de YouTube tienen su propia tarjeta).
  static String? firstUrl(String text) {
    for (final m in _url.allMatches(text)) {
      final u = m.group(1)!;
      if (RegExp(r'youtu\.?be', caseSensitive: false).hasMatch(u)) continue;
      return u.toLowerCase().startsWith('www.') ? 'https://$u' : u;
    }
    return null;
  }

  static Future<LinkPreviewData?> load(String url) {
    if (_cache.containsKey(url)) return Future.value(_cache[url]);
    return _loading[url] ??= () async {
      LinkPreviewData? data;
      try {
        final res = await api.get('link-preview', {'url': url});
        data = LinkPreviewData.fromJson(res.map);
        if (data.title.isEmpty && data.image == null) data = null;
      } catch (_) {
        data = null;
      }
      _cache[url] = data;
      _loading.remove(url);
      return data;
    }();
  }

  @override
  State<LinkPreviewCard> createState() => _LinkPreviewCardState();
}

class _LinkPreviewCardState extends State<LinkPreviewCard> {
  LinkPreviewData? _data;
  bool _done = false;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(covariant LinkPreviewCard old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _fetch();
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _fetch() {
    _wait?.cancel();
    final url = widget.url;
    if (LinkPreviewCard._cache.containsKey(url)) {
      _data = LinkPreviewCard._cache[url];
      _done = true;
      return;
    }
    _data = null;
    _done = widget.delay > Duration.zero;
    void go() => unawaited(LinkPreviewCard.load(url).then((d) {
          if (mounted && widget.url == url) {
            setState(() {
              _data = d;
              _done = true;
            });
          }
        }));
    if (widget.delay > Duration.zero) {
      _wait = Timer(widget.delay, go);
    } else {
      go();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) return _done ? const SizedBox.shrink() : _skeleton();
    final compact = widget.compact;
    final text = widget.onDark ? Colors.white : Tx.text;
    final muted = widget.onDark ? Colors.white70 : Tx.muted;
    final image = d.image;
    return GestureDetector(
      onTap: () => openUrl(context, d.url),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: widget.onDark ? Colors.black.withAlpha(46) : Tx.surface2,
          borderRadius: BorderRadius.circular(compact ? Tx.radiusMd : 18),
          border: Border.all(color: widget.onDark ? Colors.white24 : Tx.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          if (image != null)
            AspectRatio(aspectRatio: compact ? 1.91 : 1.91, child: NetImage(image, fit: BoxFit.cover)),
          Padding(
            padding: EdgeInsets.fromLTRB(compact ? 10 : 13, compact ? 8 : 10, compact ? 10 : 13, compact ? 9 : 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(CupertinoIcons.link, size: compact ? 11 : 12, color: muted),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    (d.site.isNotEmpty ? d.site : d.domain).toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tx.body(compact ? 10.5 : 11, weight: FontWeight.w700, color: muted).copyWith(letterSpacing: .4),
                  ),
                ),
              ]),
              const SizedBox(height: 3),
              Text(d.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.display(compact ? 14 : 15, weight: FontWeight.w700, color: text)),
              if (d.description.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(d.description, maxLines: compact ? 2 : 3, overflow: TextOverflow.ellipsis, style: Tx.body(compact ? 12 : 12.5, color: muted, height: 1.35)),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _skeleton() => Container(
        height: widget.compact ? 64 : 84,
        decoration: BoxDecoration(
          color: widget.onDark ? Colors.black.withAlpha(30) : Tx.surface2,
          borderRadius: BorderRadius.circular(widget.compact ? Tx.radiusMd : 18),
          border: Border.all(color: widget.onDark ? Colors.white12 : Tx.border),
        ),
        alignment: Alignment.center,
        child: const CupertinoActivityIndicator(radius: 9),
      );
}
