import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'common.dart';

/// Metadatos de un video de YouTube cargados desde GET /youtube?v=ID.
class YouTubeInfo {
  const YouTubeInfo({
    required this.id,
    required this.title,
    required this.author,
    required this.description,
    required this.thumbnailUrl,
    required this.embedUrl,
    required this.watchUrl,
    this.embeddable = true,
  });

  factory YouTubeInfo.fromJson(Json j) => YouTubeInfo(
        id: asStr(j['id']),
        title: asStr(j['title']),
        author: asStr(j['author']),
        description: asStr(j['description']),
        thumbnailUrl: asStr(j['thumbnail_url']),
        embedUrl: asStr(j['embed_url']),
        watchUrl: asStr(j['watch_url']),
        embeddable: j['embeddable'] != false,
      );

  final String id;
  final String title;
  final String author;
  final String description;
  final String thumbnailUrl;
  final String embedUrl;
  final String watchUrl;
  final bool embeddable;
}

/// Tarjeta rica de video de YouTube para publicaciones: muestra miniatura, título, canal y descripción,
/// y reproduce el video directamente dentro de la app al tocarlo.
class YouTubeCard extends StatefulWidget {
  const YouTubeCard({super.key, required this.videoId, this.interactive = true});

  final String videoId;
  final bool interactive;

  static final _re = RegExp(
    r'(?:https?://)?(?:www\.|m\.)?(?:youtube\.com/watch\?(?:[^\s&]*&)*v=|youtu\.be/|youtube\.com/(?:shorts|embed|live)/)([A-Za-z0-9_-]{11})(?:[^\s]*)?',
    caseSensitive: false,
  );

  static final Map<String, YouTubeInfo> _cache = {};

  /// Devuelve el primer ID de video de YouTube encontrado en [text], o null si no hay ninguno.
  static String? extractId(String text) {
    if (!text.toLowerCase().contains('youtu')) return null;
    return _re.firstMatch(text)?.group(1);
  }

  /// Quita la URL de YouTube del texto visible del post para que solo quede la tarjeta (y el texto extra si hubo).
  static String stripUrl(String text) {
    return text.replaceFirst(_re, '').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  @override
  State<YouTubeCard> createState() => _YouTubeCardState();
}

class _YouTubeCardState extends State<YouTubeCard> {
  YouTubeInfo? _info;
  bool _playing = false;
  WebViewController? _web;

  @override
  void initState() {
    super.initState();
    _info = YouTubeCard._cache[widget.videoId];
    if (_info == null) _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('youtube', {'v': widget.videoId});
      final info = YouTubeInfo.fromJson(res.map);
      YouTubeCard._cache[widget.videoId] = info;
      if (mounted) setState(() => _info = info);
    } catch (_) {}
  }

  void _playInline() {
    if (!widget.interactive) return;
    if (_info?.embeddable == false) {
      openUrl(context, _info?.watchUrl ?? 'https://www.youtube.com/watch?v=${widget.videoId}');
      return;
    }
    final id = widget.videoId;
    final html = '''
<!doctype html>
<html>
<head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<style>html,body,#p{margin:0;padding:0;background:#000;width:100%;height:100%;overflow:hidden}</style>
</head>
<body>
<div id="p"></div>
<script src="https://www.youtube.com/iframe_api"></script>
<script>
function onYouTubeIframeAPIReady(){
  new YT.Player('p',{
    videoId:'$id',
    playerVars:{autoplay:1,playsinline:1,rel:0,modestbranding:1,origin:'https://treviix.app'},
    events:{
      onError:function(e){
        if(e&&((e.data===101)||(e.data===150)||(e.data===153))){
          if(window.TrevixYT) TrevixYT.postMessage('blocked');
        }
      }
    }
  });
}
</script>
</body>
</html>
''';
    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel('TrevixYT', onMessageReceived: (m) {
        if (m.message == 'blocked' && mounted) {
          _stopInline();
          openUrl(context, _info?.watchUrl ?? 'https://www.youtube.com/watch?v=${widget.videoId}');
        }
      })
      ..loadHtmlString(html, baseUrl: 'https://treviix.app');
    setState(() {
      _web = ctrl;
      _playing = true;
    });
  }

  void _stopInline() {
    setState(() {
      _playing = false;
      _web = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final thumb = _info?.thumbnailUrl.isNotEmpty == true
        ? _info!.thumbnailUrl
        : 'https://i.ytimg.com/vi/${widget.videoId}/hqdefault.jpg';
    final title = _info?.title.isNotEmpty == true ? _info!.title : tr('Video de YouTube');
    final author = _info?.author ?? '';
    final desc = _info?.description ?? '';

    return Container(
      decoration: BoxDecoration(
        color: Tx.surface2,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Tx.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: _playing && _web != null
              ? Stack(fit: StackFit.expand, children: [
                  WebViewWidget(controller: _web!),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: _stopInline,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(color: Colors.black.withAlpha(170), shape: BoxShape.circle),
                        child: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 15),
                      ),
                    ),
                  ),
                ])
              : GestureDetector(
                  onTap: _playInline,
                  child: Stack(fit: StackFit.expand, children: [
                    NetImage(thumb, fit: BoxFit.cover),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.black.withAlpha(25), Colors.black.withAlpha(90)],
                        ),
                      ),
                    ),
                    Center(
                      child: Container(
                        width: 58,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF0000),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [BoxShadow(color: Colors.black.withAlpha(90), blurRadius: 14, offset: const Offset(0, 4))],
                        ),
                        child: const Icon(CupertinoIcons.play_fill, color: Colors.white, size: 22),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(165),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(CupertinoIcons.play_rectangle_fill, color: Color(0xFFFF0000), size: 13),
                          const SizedBox(width: 5),
                          Text('YouTube', style: Tx.body(11.5, weight: FontWeight.w700, color: Colors.white)),
                        ]),
                      ),
                    ),
                  ]),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(13, 10, 13, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.display(15, weight: FontWeight.w700)),
            if (author.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(author, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, weight: FontWeight.w600, color: Tx.muted)),
            ],
            if (desc.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(desc, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.subtle, height: 1.35)),
            ],
          ]),
        ),
      ]),
    );
  }
}
