import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/xmas.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import 'xmas_create_screen.dart';
import 'xmas_gifts_screen.dart';
import 'xmas_send_sheet.dart';
import 'xmas_widgets.dart';

/// Abre un árbol de Navidad. Sin [treeId] abre el propio (o la pantalla para crearlo si aún no existe).
Future<void> openXmasTree(BuildContext context, {int? treeId, int? openGiftId}) async {
  if (treeId != null && treeId > 0) {
    await push(context, XmasTreeScreen(treeId: treeId, openGiftId: openGiftId), fullscreen: true);
    return;
  }
  try {
    final season = await XmasApi.season(fresh: true);
    if (!context.mounted) return;
    final mine = season.myTreeId;
    if (mine != null && mine > 0) {
      await push(context, XmasTreeScreen(treeId: mine, openGiftId: openGiftId), fullscreen: true);
    } else if (season.isActive) {
      await push(context, const XmasCreateScreen());
    } else {
      await push(context, const XmasGiftsScreen());
    }
  } catch (e) {
    if (context.mounted) toastError(context, e);
  }
}

class XmasTreeScreen extends StatefulWidget {
  const XmasTreeScreen({super.key, required this.treeId, this.openGiftId});

  final int treeId;

  /// Regalo que se abre al entrar (desde «Recibidos»).
  final int? openGiftId;

  @override
  State<XmasTreeScreen> createState() => _XmasTreeScreenState();
}

class _XmasTreeScreenState extends State<XmasTreeScreen> with WidgetsBindingObserver {
  XmasTreeView? _view;
  Object? _error;
  WebViewController? _web;
  bool _sceneReady = false;
  bool _sceneFailed = false;
  double _progress = 0;
  bool _downloading = false;
  bool _opening = false;
  bool _retried = false;
  bool _autoOpened = false;
  Completer<void>? _openAnim;
  Timer? _watchdog;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    unawaited(_bootScene());
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_sceneReady) return;
    _js(state == AppLifecycleState.resumed ? 'xmas.resume()' : 'xmas.pause()');
  }

  Future<void> _load() async {
    try {
      final v = await XmasApi.tree(widget.treeId);
      if (!mounted) return;
      setState(() {
        _view = v;
        _error = null;
      });
      _pushGifts();
      _maybeAutoOpen();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _bootScene() async {
    setState(() {
      _sceneFailed = false;
      _sceneReady = false;
      _progress = 0;
    });
    try {
      await XmasStore.installBundle();
      final ready = await XmasStore.ready();
      if (!ready && mounted) setState(() => _downloading = true);
      await XmasStore.ensureModels(onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      });
      final port = await XmasStore.serverPort();
      if (!mounted) return;
      late final WebViewController c;
      c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF070B1A))
        ..addJavaScriptChannel('TrevixXmas', onMessageReceived: (m) => _onMessage(m.message))
        ..setNavigationDelegate(NavigationDelegate(
          onWebResourceError: (e) {
            if (!(e.isForMainFrame ?? true) || !mounted || _sceneReady) return;
            _retryOrFail(c);
          },
        ));
      await c.loadRequest(Uri.parse('http://127.0.0.1:$port/index.html'));
      _watchdog?.cancel();
      _watchdog = Timer(const Duration(seconds: 45), () {
        if (mounted && !_sceneReady) _retryOrFail(c);
      });
      if (mounted) {
        setState(() {
          _web = c;
          _downloading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sceneFailed = true;
        _downloading = false;
      });
      if (e is XmasOfflineException) toast(context, tr(e.toString()), error: true);
    }
  }

  Future<void> _retryOrFail(WebViewController c) async {
    if (_retried) {
      if (mounted) setState(() => _sceneFailed = true);
      return;
    }
    _retried = true;
    try {
      final port = await XmasStore.serverPort(fresh: true);
      await c.loadRequest(Uri.parse('http://127.0.0.1:$port/index.html'));
    } catch (_) {
      if (mounted) setState(() => _sceneFailed = true);
    }
  }

  Widget _sceneView(WebViewController c) {
    final platform = c.platform;
    if (platform is AndroidWebViewController) {
      return WebViewWidget.fromPlatformCreationParams(
        params: AndroidWebViewWidgetCreationParams(controller: platform, displayWithHybridComposition: true),
      );
    }
    return WebViewWidget(controller: c);
  }

  Future<void> _js(String code) async {
    try {
      await _web?.runJavaScript(code);
    } catch (_) {}
  }

  static String _giftsJs(Iterable<XmasGift> gifts) => jsonEncode([
        for (final g in gifts)
          {
            'id': g.id,
            'color': g.color,
            'hex': g.raw['hex'],
            'scale': g.raw['scale'],
            'texture': g.texture,
            'bow': g.bow,
            'status': g.status,
          }
      ]);

  void _pushGifts() {
    final v = _view;
    if (v == null || !_sceneReady) return;
    _js('xmas.setGifts(${_giftsJs(v.gifts)})');
  }

  void _onMessage(String raw) {
    if (!mounted) return;
    Map<String, dynamic> j;
    try {
      j = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return;
    }
    switch (j['t']) {
      case 'progress':
        setState(() => _progress = asDouble(j['p']));
      case 'ready':
        _watchdog?.cancel();
        setState(() => _sceneReady = true);
        _pushGifts();
        _maybeAutoOpen();
      case 'tap':
        _onGiftTap(asInt(j['id']));
      case 'tree':
        if (_view?.canSend ?? false) unawaited(_send());
      case 'opened':
        final c = _openAnim;
        if (c != null && !c.isCompleted) c.complete();
    }
  }

  void _maybeAutoOpen() {
    final id = widget.openGiftId;
    final v = _view;
    if (_autoOpened || id == null || v == null || !_sceneReady) return;
    _autoOpened = true;
    final g = v.gifts.where((g) => g.id == id).firstOrNull;
    if (g != null && g.isPending && v.isOwner && v.season.canOpen) unawaited(_open(g));
  }

  void _onGiftTap(int id) {
    final v = _view;
    if (v == null) return;
    final g = v.gifts.where((g) => g.id == id).firstOrNull;
    if (g == null) return;
    _js('xmas.focusGift($id)');
    if (v.isOwner && g.isPending) {
      if (v.season.canOpen) {
        unawaited(_open(g));
      } else {
        toast(context, tr('Es un regalo secreto: lo podrás abrir cuando termine la temporada.'));
      }
      return;
    }
    if (g.mine || (v.isOwner && g.isOpened)) {
      unawaited(showXmasGiftDetail(context, g, v.season, recipientView: v.isOwner));
      return;
    }
    toast(context, tr('Es un regalo secreto para {name}.', {'name': v.owner?.displayName ?? ''}));
  }

  Future<void> _send() async {
    final v = _view;
    if (v == null) return;
    if (_sceneReady) _js('xmas.pause()');
    final res = await showXmasSendSheet(context, v);
    if (_sceneReady) _js('xmas.resume()');
    if (res == null || !mounted) return;
    final gifts = asList(res['gifts'], XmasGift.fromJson);
    if (_sceneReady && gifts.isNotEmpty) _js('xmas.addGifts(${_giftsJs(gifts)})');
    toast(context, asStr(res['message'], tr('¡Dejaste tu regalo bajo el árbol!')));
    unawaited(_reloadQuiet());
  }

  Future<void> _reloadQuiet() async {
    try {
      final v = await XmasApi.tree(widget.treeId);
      if (mounted) setState(() => _view = v);
    } catch (_) {}
  }

  Future<void> _openNext() async {
    final g = _view?.gifts.where((g) => g.isPending).firstOrNull;
    if (g != null) await _open(g);
  }

  /// Abre un regalo: el servidor lo acredita y después se ve la animación 3D y lo que había dentro.
  Future<void> _open(XmasGift g) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final res = await XmasApi.open(g.id);
      if (!mounted) return;
      final opened = XmasGift.fromJson(asMap(res['gift']));
      if (_sceneReady) {
        final anim = _openAnim = Completer<void>();
        _js('xmas.openGift(${g.id})');
        await anim.future.timeout(const Duration(seconds: 4), onTimeout: () {});
      }
      if (!mounted) return;
      await showXmasReveal(context, opened, _view!.season, message: asStr(res['message']));
      unawaited(_reloadQuiet());
    } catch (e) {
      if (mounted) toastError(context, e);
      unawaited(_reloadQuiet());
    } finally {
      _openAnim = null;
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).viewPadding;
    final v = _view;
    return TxDark.scope(
      context,
      Scaffold(
        backgroundColor: const Color(0xFF070B1A),
        body: Stack(fit: StackFit.expand, children: [
          if (_web != null && !_sceneFailed) _sceneView(_web!),
          if (_sceneFailed) const XmasFallbackBackdrop(),
          if (!_sceneReady && !_sceneFailed) _loadingLayer(),
          Positioned(top: 0, left: 0, right: 0, child: _topBar(pad, v)),
          Positioned(left: 0, right: 0, bottom: 0, child: _panel(pad, v)),
          if (_opening) const Positioned.fill(child: IgnorePointer(child: ColoredBox(color: Color(0x33000000)))),
        ]),
      ),
    );
  }

  Widget _loadingLayer() {
    return Container(
      color: const Color(0xFF070B1A),
      alignment: const Alignment(0, -.25),
      padding: const EdgeInsets.symmetric(horizontal: 48),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const XmasTreeMark(size: 84),
        const SizedBox(height: 14),
        Text(_downloading ? tr('Descargando el árbol a tu teléfono…') : tr('Encendiendo las luces…'),
            textAlign: TextAlign.center, style: TxDark.body(14, color: TxDark.muted)),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 6,
            child: Stack(children: [
              const Positioned.fill(child: ColoredBox(color: TxDark.surface4)),
              FractionallySizedBox(
                widthFactor: _progress.clamp(0.02, 1.0),
                child: const DecoratedBox(decoration: BoxDecoration(gradient: xmasRedGradient)),
              ),
            ]),
          ),
        ),
        if (_downloading) ...[
          const SizedBox(height: 10),
          Text(tr('Solo la primera vez: después se abre al instante.'), textAlign: TextAlign.center, style: TxDark.body(12, color: TxDark.subtle)),
        ],
      ]),
    );
  }

  Widget _topBar(EdgeInsets pad, XmasTreeView? v) {
    final owner = v?.owner;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, pad.top + 8, 12, 0),
      child: Row(children: [
        XmasGlassIcon(icon: CupertinoIcons.xmark, onTap: () => Navigator.of(context).pop()),
        const SizedBox(width: 10),
        if (owner != null)
          Expanded(
            child: GestureDetector(
              onTap: () => openProfile(context, owner.username),
              child: XmasGlass(
                padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                child: Row(children: [
                  Avatar(user: owner, size: 30),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(v!.isOwner ? tr('Mi árbol de Navidad') : tr('Árbol de {name}', {'name': owner.displayName}),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TxDark.body(13.5, weight: FontWeight.w700)),
                      Text('REGALOS DE NAVIDAD ${v.seasonYear}', style: TxDark.body(10.5, weight: FontWeight.w700, color: xmasGold)),
                    ]),
                  ),
                ]),
              ),
            ),
          )
        else
          const Spacer(),
        const SizedBox(width: 10),
        if (v != null && v.webUrl.isNotEmpty)
          XmasGlassIcon(
            icon: CupertinoIcons.share,
            onTap: () => Share.share(v.isOwner
                ? tr('¡Déjame un regalo bajo mi árbol de Navidad en TREVIX! {url}', {'url': v.webUrl})
                : tr('Mira el árbol de Navidad de {name} en TREVIX: {url}', {'name': v.owner?.displayName ?? '', 'url': v.webUrl})),
          ),
        const SizedBox(width: 8),
        XmasGlassIcon(icon: CupertinoIcons.gift, onTap: () => push(context, const XmasGiftsScreen())),
      ]),
    );
  }

  Widget _panel(EdgeInsets pad, XmasTreeView? v) {
    if (v == null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(14, 0, 14, pad.bottom + 14),
        child: XmasGlass(
          padding: const EdgeInsets.all(14),
          radius: 22,
          child: _error != null
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(errorText(_error!), textAlign: TextAlign.center, style: TxDark.body(14)),
                  const SizedBox(height: 10),
                  SoftButton(label: tr('Reintentar'), icon: CupertinoIcons.arrow_clockwise, onPressed: _load),
                ])
              : const SizedBox(height: 60, child: Center(child: CupertinoActivityIndicator(color: Colors.white))),
        ),
      );
    }
    final s = v.stats;
    final pending = v.gifts.where((g) => g.isPending).length;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, pad.bottom + 12),
      child: XmasGlass(
        radius: 24,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (v.message.isNotEmpty) ...[
            Text(v.message, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TxDark.body(14, height: 1.35)),
            const SizedBox(height: 10),
          ],
          Row(children: [
            XmasStat(icon: CupertinoIcons.gift_fill, value: compact(s.gifts), label: tr('Regalos')),
            const SizedBox(width: 8),
            XmasStat(icon: CupertinoIcons.person_2_fill, color: const Color(0xFF60A5FA), value: compact(s.participants), label: tr('Participantes')),
            const SizedBox(width: 8),
            if (v.season.isActive && v.isCurrent)
              XmasStat(icon: CupertinoIcons.hourglass, color: xmasRed, value: compact(s.daysRemaining), label: s.daysRemaining == 1 ? tr('Día') : tr('Días'))
            else if (v.isOwner && s.raised != null)
              XmasStat(icon: CupertinoIcons.money_dollar_circle_fill, color: xmasGreen, value: s.raised!.formatted, label: tr('Recibido'))
            else
              XmasStat(icon: CupertinoIcons.sparkles, value: compact(s.opened), label: tr('Abiertos')),
          ]),
          const SizedBox(height: 10),
          if (v.season.isActive && v.isCurrent) ...[
            XmasCountdown(season: v.season),
            const SizedBox(height: 10),
          ],
          ..._actions(v, pending),
        ]),
      ),
    );
  }

  List<Widget> _actions(XmasTreeView v, int pending) {
    if (v.canSend) {
      return [
        XmasButton(label: tr('Dejar un regalo'), icon: CupertinoIcons.gift_fill, onPressed: _send),
        const SizedBox(height: 6),
        Text(tr('Es secreto: {name} solo verá el regalo bajo su árbol hasta que termine la temporada.', {'name': v.owner?.displayName ?? ''}),
            textAlign: TextAlign.center, style: TxDark.body(11.5, color: TxDark.subtle, height: 1.3)),
      ];
    }
    if (v.isOwner && v.season.canOpen && pending > 0) {
      return [
        Text(tr('¡Es hora de abrir tus regalos!'), textAlign: TextAlign.center, style: TxDark.display(16, weight: FontWeight.w800, color: xmasGold)),
        const SizedBox(height: 8),
        XmasButton(
          label: pending == 1 ? tr('Abrir mi regalo') : tr('Abrir el siguiente regalo ({n})', {'n': pending}),
          icon: CupertinoIcons.gift_fill,
          loading: _opening,
          onPressed: _opening ? null : _openNext,
        ),
        const SizedBox(height: 6),
        Text(tr('También puedes tocar cada regalo bajo el árbol.'), textAlign: TextAlign.center, style: TxDark.body(11.5, color: TxDark.subtle)),
      ];
    }
    if (v.isOwner && v.season.isActive) {
      return [
        Text(tr('Tus regalos son secretos hasta el final de la temporada. Comparte tu árbol para recibir más.'),
            textAlign: TextAlign.center, style: TxDark.body(12.5, color: TxDark.muted, height: 1.35)),
        const SizedBox(height: 8),
        SoftButton(
          label: tr('Compartir mi árbol'),
          icon: CupertinoIcons.share,
          expand: true,
          height: 44,
          onPressed: () => Share.share(tr('¡Déjame un regalo bajo mi árbol de Navidad en TREVIX! {url}', {'url': v.webUrl})),
        ),
      ];
    }
    return [
      Text(v.isCurrent ? v.season.statusLabel : tr('Recuerdo de la Navidad {year}', {'year': v.seasonYear}),
          textAlign: TextAlign.center, style: TxDark.body(13, color: TxDark.muted)),
    ];
  }
}
