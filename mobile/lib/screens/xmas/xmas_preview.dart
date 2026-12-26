import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/xmas.dart';
import 'xmas_widgets.dart';

/// Regalo en 3D girando (archivos locales del teléfono, sin descargar modelos).
/// Cada cambio de [gift] se envía a la escena; si el WebView falla queda la muestra 2D.
class XmasGiftPreview extends StatefulWidget {
  const XmasGiftPreview({super.key, required this.gift, required this.fallbackColor, this.fallbackHex});

  /// `{color, hex, scale, texture, bow, to}` tal como lo entiende `XmasScene.preview`.
  final Map<String, Object?> gift;
  final String fallbackColor;
  final String? fallbackHex;

  @override
  State<XmasGiftPreview> createState() => _XmasGiftPreviewState();
}

class _XmasGiftPreviewState extends State<XmasGiftPreview> {
  WebViewController? _web;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      await XmasStore.installBundle();
      final port = await XmasStore.serverPort();
      if (!mounted) return;
      final c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF0B1424))
        ..addJavaScriptChannel('TrevixXmas', onMessageReceived: (m) {
          if (!m.message.contains('"ready"') || !mounted) return;
          setState(() => _ready = true);
          _push();
        })
        ..setNavigationDelegate(NavigationDelegate(onWebResourceError: (e) {
          if ((e.isForMainFrame ?? true) && mounted && !_ready) setState(() => _failed = true);
        }));
      await c.loadRequest(Uri.parse('http://127.0.0.1:$port/preview.html'));
      if (mounted) setState(() => _web = c);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void didUpdateWidget(covariant XmasGiftPreview old) {
    super.didUpdateWidget(old);
    if (jsonEncode(old.gift) != jsonEncode(widget.gift)) _push();
  }

  void _push() {
    if (!_ready) return;
    _web?.runJavaScript('window.xmasPreview && xmasPreview.set(${jsonEncode(widget.gift)})').catchError((_) {});
  }

  Widget _view(WebViewController c) {
    final platform = c.platform;
    if (platform is AndroidWebViewController) {
      return WebViewWidget.fromPlatformCreationParams(
        params: AndroidWebViewWidgetCreationParams(controller: platform, displayWithHybridComposition: true),
      );
    }
    return WebViewWidget(controller: c);
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    return Stack(fit: StackFit.expand, children: [
      const DecoratedBox(decoration: BoxDecoration(gradient: xmasNightGradient)),
      if (web != null && !_failed) _view(web),
      if (!_ready || _failed)
        IgnorePointer(
          child: DecoratedBox(
            decoration: const BoxDecoration(gradient: xmasNightGradient),
            child: Stack(fit: StackFit.expand, children: [
              const XmasSnow(density: .5),
              Center(child: XmasGiftSwatch(color: widget.fallbackColor, hex: widget.fallbackHex, size: 92)),
              if (!_failed) const Positioned(right: 12, bottom: 12, child: CupertinoActivityIndicator(color: Colors.white)),
            ]),
          ),
        ),
      Positioned(
        left: 10,
        top: 10,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: Tx.alpha(Colors.black, .35), borderRadius: BorderRadius.circular(99), border: Border.all(color: Tx.alpha(xmasGold, .35))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(CupertinoIcons.cube_box, size: 12, color: xmasGold),
              const SizedBox(width: 5),
              Text(_failed ? tr('Vista previa') : tr('Vista 3D · desliza para girar'), style: TxDark.body(10.5, weight: FontWeight.w600, color: Colors.white)),
            ]),
          ),
        ),
      ),
    ]);
  }
}
