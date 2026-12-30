import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/api.dart';
import '../../core/appearance.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import '../../widgets/settings_tiles.dart';

/// Última ubicación de la otra persona de un chat.
class ChatLocation {
  const ChatLocation({required this.lat, required this.lng, this.accuracy, this.place, this.updatedAt});

  static ChatLocation? maybe(dynamic v) {
    if (v is! Map) return null;
    final j = asMap(v);
    if (j['lat'] == null || j['lng'] == null) return null;
    return ChatLocation(
      lat: asDouble(j['lat']),
      lng: asDouble(j['lng']),
      accuracy: asIntOrNull(j['accuracy']),
      place: asStrOrNull(j['place']),
      updatedAt: asDate(j['updated_at']),
    );
  }

  final double lat;
  final double lng;
  final int? accuracy;
  final String? place;
  final DateTime? updatedAt;

  String get when {
    final at = updatedAt;
    if (at == null) return tr('Última ubicación compartida');
    final now = DateTime.now();
    final days = (DateTime(now.year, now.month, now.day).difference(DateTime(at.year, at.month, at.day)).inHours / 24).round();
    final time = chatClock12(at);
    if (days <= 0) return tr('Entró hoy a las {time}', {'time': time});
    if (days == 1) return tr('Entró ayer a las {time}', {'time': time});
    return tr('Entró el {day} a las {time}', {'day': shortDay(at), 'time': time});
  }
}

/// Sección «Ubicación» de la información del chat. No ocupa espacio si la otra persona no comparte su mapa.
class ChatLocationSection extends StatefulWidget {
  const ChatLocationSection({super.key, required this.conversation, this.refresh = 0});

  final Conversation conversation;
  final int refresh;

  @override
  State<ChatLocationSection> createState() => _ChatLocationSectionState();
}

class _ChatLocationSectionState extends State<ChatLocationSection> {
  ChatLocation? _location;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ChatLocationSection old) {
    super.didUpdateWidget(old);
    if (old.refresh != widget.refresh) _load();
  }

  Future<void> _load() async {
    try {
      final res = await api.get('conversations/${widget.conversation.id}/location');
      if (mounted) setState(() => _location = ChatLocation.maybe(res.map['location']));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final location = _location;
    if (location == null) return const SizedBox.shrink();
    final c = widget.conversation;
    void open() => push(context, ChatLocationScreen(conversation: c, location: location), fullscreen: true);
    return SettingsGroup(title: tr('Ubicación'), children: [
      Semantics(
        button: true,
        label: tr('Abrir mapa'),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 210,
              child: Stack(fit: StackFit.expand, children: [
                IgnorePointer(child: LocationMap3D(location: location, user: c.user)),
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(color: Tx.alpha(Tx.bg, .78), shape: BoxShape.circle),
                    child: Icon(CupertinoIcons.arrow_up_left_arrow_down_right, size: 15, color: Tx.text),
                  ),
                ),
              ]),
            ),
            _LocationCaption(location: location),
          ]),
        ),
      ),
    ]);
  }
}

class _LocationCaption extends StatelessWidget {
  const _LocationCaption({required this.location});

  final ChatLocation location;

  @override
  Widget build(BuildContext context) {
    final place = location.place;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      child: Row(children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(Tx.radiusSm)),
          child: const Icon(CupertinoIcons.location_fill, size: 16, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(place ?? tr('Última ubicación'), maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(14.5, weight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(location.when, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tx.body(12.5, color: Tx.muted)),
          ]),
        ),
      ]),
    );
  }
}

class ChatLocationScreen extends StatelessWidget {
  const ChatLocationScreen({super.key, required this.conversation, required this.location});

  final Conversation conversation;
  final ChatLocation location;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GlassBar(title: conversation.title),
      body: Stack(children: [
        Positioned.fill(child: LocationMap3D(location: location, user: conversation.user, interactive: true)),
        Positioned(
          left: 14,
          right: 14,
          bottom: 28 + MediaQuery.paddingOf(context).bottom,
          child: Container(
            decoration: BoxDecoration(
              color: Tx.alpha(Tx.surface1, .94),
              borderRadius: BorderRadius.circular(Tx.radiusLg),
              border: Border.all(color: Tx.border),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _LocationCaption(location: location),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: SoftButton(
                  label: tr('Abrir en Mapas'),
                  icon: CupertinoIcons.arrow_turn_up_right,
                  expand: true,
                  onPressed: () {
                    final lat = location.lat, lng = location.lng;
                    openUrl(
                      context,
                      defaultTargetPlatform == TargetPlatform.iOS
                          ? 'https://maps.apple.com/?ll=$lat,$lng&q=${Uri.encodeQueryComponent(conversation.title)}'
                          : 'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                    );
                  },
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Mapa 3D inclinado con MapLibre GL y OpenFreeMap dentro de un WebView.
class LocationMap3D extends StatefulWidget {
  const LocationMap3D({super.key, required this.location, required this.user, this.interactive = false});

  final ChatLocation location;
  final User user;
  final bool interactive;

  @override
  State<LocationMap3D> createState() => _LocationMap3DState();
}

class _LocationMap3DState extends State<LocationMap3D> {
  WebViewController? _web;
  bool _ready = false;
  bool _failed = false;
  Timer? _timeout;
  bool? _dark;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dark != Tx.isDark) {
      _dark = Tx.isDark;
      _start();
    }
  }

  @override
  void didUpdateWidget(LocationMap3D old) {
    super.didUpdateWidget(old);
    if (old.location.lat != widget.location.lat || old.location.lng != widget.location.lng) _start();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  void _start() {
    _timeout?.cancel();
    _ready = false;
    _failed = false;
    try {
      late final WebViewController web;
      web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Tx.surface2)
        ..addJavaScriptChannel('TrevixMap', onMessageReceived: (m) {
          if (!mounted || _web != web) return;
          _timeout?.cancel();
          setState(() {
            _ready = m.message == 'ready';
            _failed = !_ready;
          });
        })
        ..setNavigationDelegate(NavigationDelegate(
          onNavigationRequest: (r) => r.url.startsWith('https://treviix.app') || r.url == 'about:blank'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ))
        ..loadHtmlString(_html(), baseUrl: 'https://treviix.app/');
      _web = web;
      _timeout = Timer(const Duration(seconds: 20), () {
        if (mounted && !_ready) setState(() => _failed = true);
      });
    } catch (_) {
      _web = null;
      _failed = true;
    }
  }

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  String _html() {
    final b = Tx.brandColors;
    final name = widget.user.displayName.trim();
    final config = jsonEncode({
      'lat': widget.location.lat,
      'lng': widget.location.lng,
      'dark': Tx.isDark,
      'interactive': widget.interactive,
      'still': Appearance.motionReduced(context),
      'avatar': widget.user.avatarUrl ?? '',
      'initial': name.isEmpty ? '#' : name.characters.first.toUpperCase(),
      'core': _hex(b.core),
      'mid': _hex(b.mid),
      'secondary': _hex(b.secondary),
      'bg': _hex(Tx.surface2),
      'recenter': tr('Centrar'),
    }).replaceAll('<', r'\u003c');
    return _template.replaceFirst('__CONFIG__', config);
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    return Stack(fit: StackFit.expand, children: [
      ColoredBox(color: Tx.surface2),
      if (web != null && !_failed)
        WebViewWidget(
          controller: web,
          gestureRecognizers: widget.interactive ? {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)} : const {},
        ),
      if (!_ready)
        ColoredBox(
          color: Tx.surface2,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(gradient: Tx.brand, shape: BoxShape.circle),
                child: Avatar(user: widget.user, size: 48),
              ),
              const SizedBox(height: 12),
              if (_failed) ...[
                Text(tr('No se pudo cargar el mapa.'), style: Tx.body(13, color: Tx.muted)),
                if (widget.interactive) ...[
                  const SizedBox(height: 10),
                  SoftButton(label: tr('Reintentar'), onPressed: () => setState(_start)),
                ],
              ] else
                const CupertinoActivityIndicator(),
            ]),
          ),
        ),
    ]);
  }
}

const _template = r'''<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<link rel="stylesheet" href="https://unpkg.com/maplibre-gl@4.7.1/dist/maplibre-gl.css">
<style>
html,body,#map{margin:0;width:100%;height:100%;overflow:hidden;background:transparent}
.pin{display:flex;flex-direction:column;align-items:center;pointer-events:none}
.ring{width:52px;height:52px;border-radius:50%;padding:3px;box-sizing:border-box;box-shadow:0 8px 20px rgba(0,0,0,.35)}
.face{width:100%;height:100%;border-radius:50%;overflow:hidden;display:flex;align-items:center;justify-content:center;
 color:#fff;font:700 20px -apple-system,system-ui,sans-serif;border:2px solid #fff;box-sizing:border-box;background:#27272a}
.face img{width:100%;height:100%;object-fit:cover}
.stem{width:3px;height:14px;border-radius:2px}
.dot{width:12px;height:12px;border-radius:50%;border:2px solid #fff;box-sizing:border-box;margin-top:-2px}
#center{position:absolute;top:14px;right:14px;width:42px;height:42px;padding:0;border-radius:50%;border:1px solid rgba(127,127,140,.35);display:none;
 align-items:center;justify-content:center;box-shadow:0 4px 14px rgba(0,0,0,.25);z-index:2}
.maplibregl-ctrl-attrib{font-size:10px}
</style></head><body><div id="map"></div>
<button id="center"><svg width="20" height="20" viewBox="0 0 24 24"><path d="M21 3 3 10.5l7.5 3 3 7.5z"/></svg></button>
<script>
var C=__CONFIG__;
function send(m){try{TrevixMap.postMessage(m)}catch(e){}}
document.body.style.background=C.bg;
function boot(){
 try{
  var view={center:[C.lng,C.lat],zoom:16.4,pitch:60,bearing:-20};
  var map=new maplibregl.Map({container:'map',style:'https://tiles.openfreemap.org/styles/'+(C.dark?'dark':'liberty'),
   center:view.center,zoom:C.still?view.zoom:15.2,pitch:C.still?view.pitch:20,bearing:C.still?view.bearing:0,
   interactive:C.interactive,attributionControl:{compact:true},maxPitch:70,fadeDuration:C.still?0:200});
  var pad={top:0,left:0,right:0,bottom:C.interactive?150:0};
  map.jumpTo({center:view.center,padding:pad});
  var loaded=false;
  map.on('error',function(e){if(!loaded&&e&&e.error&&!e.sourceId&&!e.tile){send('error')}});
  map.on('load',function(){
   loaded=true;
   var layers=map.getStyle().layers,label;
   for(var i=0;i<layers.length;i++){
    var l=layers[i];
    if(l.type==='fill-extrusion'){map.removeLayer(l.id);continue}
    if(!label&&l.type==='symbol'&&l.layout&&l.layout['text-field'])label=l.id;
   }
   map.addLayer({id:'trevix-3d',source:'openmaptiles','source-layer':'building',type:'fill-extrusion',minzoom:14,
    filter:['!=',['get','hide_3d'],true],
    paint:{'fill-extrusion-color':C.dark?['interpolate',['linear'],['coalesce',['get','render_height'],6],0,'#3a3a48',80,'#5c5c74']:
      ['interpolate',['linear'],['coalesce',['get','render_height'],6],0,'#e4e4ec',80,'#c9c9d8'],
     'fill-extrusion-height':['coalesce',['get','render_height'],6],
     'fill-extrusion-base':['coalesce',['get','render_min_height'],0],
     'fill-extrusion-opacity':0.85}},label);
   var grad='linear-gradient(135deg,'+C.mid+','+C.core+','+C.secondary+')';
   var pin=document.createElement('div');pin.className='pin';
   var ring=document.createElement('div');ring.className='ring';ring.style.background=grad;
   var face=document.createElement('div');face.className='face';face.style.background=grad;face.textContent=C.initial;
   if(C.avatar){var img=new Image();img.onload=function(){face.textContent='';face.appendChild(img)};img.src=C.avatar}
   ring.appendChild(face);
   var stem=document.createElement('div');stem.className='stem';stem.style.background=C.core;
   var dot=document.createElement('div');dot.className='dot';dot.style.background=C.core;
   pin.appendChild(ring);pin.appendChild(stem);pin.appendChild(dot);
   new maplibregl.Marker({element:pin,anchor:'bottom',offset:[0,6]}).setLngLat(view.center).addTo(map);
   var attrib=document.querySelector('.maplibregl-ctrl-attrib');
   if(attrib)attrib.classList.remove('maplibregl-compact-show');
   map.easeTo({center:view.center,padding:pad,zoom:view.zoom,pitch:view.pitch,bearing:view.bearing,duration:C.still?0:1400});
   if(C.interactive){
    var btn=document.getElementById('center');btn.style.display='flex';btn.setAttribute('aria-label',C.recenter);
    btn.style.background=C.dark?'#18181b':'#fff';btn.querySelector('path').setAttribute('fill',C.core);
    btn.onclick=function(){map.easeTo({center:view.center,padding:pad,zoom:view.zoom,pitch:view.pitch,bearing:view.bearing,duration:C.still?0:600})};
   }
   send('ready');
  });
 }catch(e){send('error')}
}
</script>
<script src="https://unpkg.com/maplibre-gl@4.7.1/dist/maplibre-gl.js" onload="boot()" onerror="send('error')"></script>
</body></html>''';
