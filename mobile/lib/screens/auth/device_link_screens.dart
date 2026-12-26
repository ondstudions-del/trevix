import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cryptography/cryptography.dart' show SimpleKeyPair;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/api.dart';
import '../../core/appearance.dart';
import '../../core/e2ee.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/vincode/vincode_codec.dart';
import '../../models/models.dart';
import '../../widgets/common.dart';
import 'auth_widgets.dart';

/// Cuenta autenticada: VINCRIPTAR (escanea / introduce código y autoriza).
class LinkHostScreen extends StatefulWidget {
  const LinkHostScreen({super.key});

  @override
  State<LinkHostScreen> createState() => _LinkHostScreenState();
}

class _LinkHostScreenState extends State<LinkHostScreen> with SingleTickerProviderStateMixin {
  final _manual = TextEditingController();
  final MobileScannerController _scanner = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
  );
  bool _busy = false;
  int? _id;
  String? _guestName;
  String? _guestType;
  String? _guestKey;
  String _phase = 'scan'; // scan | confirm
  Object? _error;
  String? _lastCode;
  bool _torch = false;
  bool _flash = false;
  late final AnimationController _ring = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _manual.dispose();
    _ring.dispose();
    _scanner.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_busy || _phase != 'scan') return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      final code = parseVincodePayload(raw) ?? normalizeVincode(raw);
      if (code.length >= 6 && code != _lastCode) {
        _lastCode = code;
        _scan(code);
        return;
      }
    }
  }

  Future<void> _scan(String raw) async {
    final code = parseVincodePayload(raw) ?? normalizeVincode(raw);
    if (code.length < 6 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _scanner.stop();
      final res = await api.post('auth/vincriptar/scan', {'code': code});
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _flash = true;
        _id = asInt(res.map['id']);
        _guestName = asStr(res.map['guest_device_name'], tr('Dispositivo'));
        _guestType = asStr(res.map['guest_device_type'], 'other');
        _guestKey = asStr(res.map['guest_e2ee_public']);
        _phase = 'confirm';
        _busy = false;
      });
      Future<void>.delayed(const Duration(milliseconds: 220), () {
        if (mounted) setState(() => _flash = false);
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
          _phase = 'scan';
        });
        toastError(context, e);
        await _scanner.start();
      }
    }
  }

  Future<void> _approve() async {
    final id = _id;
    if (id == null || _busy) return;
    setState(() => _busy = true);
    try {
      String? box;
      final guestKey = _guestKey;
      final uid = context.read<AppState>().me?.user.id;
      if (guestKey != null && guestKey.isNotEmpty && uid != null) {
        try {
          await e2ee.unlocking;
          if (!e2ee.ready) await e2ee.load(uid);
          box = await e2ee.sealForLink(guestKey);
        } catch (_) {
          box = null;
        }
      }
      await api.post('auth/vincriptar/approve', {'id': id, if (box != null) 'e2ee_box': box});
      if (!mounted) return;
      toast(context, tr('Dispositivo vinculado.'));
      Navigator.maybePop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toastError(context, e);
      }
    }
  }

  Future<void> _reject() async {
    final id = _id;
    if (id == null || _busy) return;
    setState(() => _busy = true);
    try {
      await api.post('auth/vincriptar/reject', {'id': id});
      if (!mounted) return;
      toast(context, tr('Rechazaste la vinculación.'));
      Navigator.maybePop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toastError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = Appearance.motionReduced(context);
    return Scaffold(
      backgroundColor: Tx.bg,
      body: AuthBackground(
        child: SafeArea(
          child: Column(children: [
            _VinTopBar(onClose: () => Navigator.maybePop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 36),
                children: [
                  _VinHero(
                    title: tr('VINCRIPTAR'),
                    subtitle: _phase == 'confirm'
                        ? tr('Confirma la vinculación')
                        : tr('Escanea el código QR o escribe el código de enlace.'),
                  ),
                  const SizedBox(height: 22),
                  if (_phase == 'scan') ...[
                    Stack(
                      alignment: Alignment.topRight,
                      children: [
                        _ScanFrame(
                          ring: reduce ? null : _ring,
                          flash: _flash,
                          child: MobileScanner(
                            controller: _scanner,
                            onDetect: _onDetect,
                            errorBuilder: (_, __, ___) => _CameraEmpty(),
                          ),
                        ),
                        Positioned(
                          top: 10,
                          right: 10,
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(99)),
                            child: CupertinoButton(
                              padding: const EdgeInsets.all(10),
                              onPressed: () async {
                                await _scanner.toggleTorch();
                                if (mounted) setState(() => _torch = !_torch);
                              },
                              child: Icon(_torch ? CupertinoIcons.lightbulb_fill : CupertinoIcons.lightbulb, color: Tx.cyan, size: 22),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _manual,
                      textCapitalization: TextCapitalization.characters,
                      textAlign: TextAlign.center,
                      style: Tx.display(22).copyWith(letterSpacing: 3),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\-]')),
                        _VincodeMaskFormatter(),
                        LengthLimitingTextInputFormatter(9),
                      ],
                      decoration: fieldDecoration(tr('Código')).copyWith(
                        filled: true,
                        fillColor: Tx.surface1,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(errorText(_error!), textAlign: TextAlign.center, style: Tx.body(13.5, color: Tx.danger)),
                    ],
                    const SizedBox(height: 16),
                    GradientButton(
                      label: tr('Continuar'),
                      loading: _busy,
                      onPressed: () => _scan(_manual.text),
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Tx.surface1,
                        borderRadius: BorderRadius.circular(Tx.radiusLg),
                        border: Border.all(color: Tx.border),
                        boxShadow: [
                          BoxShadow(color: Tx.alpha(Tx.cyan, .12), blurRadius: 28, offset: const Offset(0, 10)),
                        ],
                      ),
                      child: Column(children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: [Tx.alpha(Tx.cyan, .35), Tx.alpha(const Color(0xFF8B5CF6), .35)]),
                          ),
                          child: Icon(CupertinoIcons.device_phone_portrait, size: 30, color: Tx.cyan),
                        ),
                        const SizedBox(height: 14),
                        Text(_guestName ?? tr('Dispositivo'), style: Tx.body(17, weight: FontWeight.w700)),
                        if (_guestType != null)
                          Text(tr(_deviceTypeLabel(_guestType!)), style: Tx.body(13, color: Tx.muted)),
                        const SizedBox(height: 10),
                        Text(
                          tr('«{device}» quiere entrar. ¿Lo apruebas?', {'device': _guestName ?? tr('Dispositivo')}),
                          textAlign: TextAlign.center,
                          style: Tx.body(14.5, color: Tx.muted, height: 1.35),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 18),
                    GradientButton(label: tr('Autorizar'), loading: _busy, onPressed: _approve),
                    const SizedBox(height: 10),
                    SoftButton(label: tr('Rechazar'), expand: true, height: 46, onPressed: _busy ? null : _reject),
                  ],
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

String _deviceTypeLabel(String type) => switch (type) {
      'web' => 'Navegador web',
      'desktop' => 'Escritorio',
      'tablet' => 'Tableta',
      'phone' => 'Teléfono',
      _ => 'Dispositivo',
    };

/// Dispositivo nuevo: genera VINCODE y espera autorización.
class LinkGuestScreen extends StatefulWidget {
  const LinkGuestScreen({super.key});

  @override
  State<LinkGuestScreen> createState() => _LinkGuestScreenState();
}

class _LinkGuestScreenState extends State<LinkGuestScreen> {
  /// Par efímero para recibir la clave de los chats del teléfono que autoriza.
  SimpleKeyPair? _linkPair;
  int? _id;
  String? _code;
  DateTime? _expiresAt;
  String _status = 'loading';
  Object? _error;
  Timer? _poll;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _status = 'loading';
    });
    try {
      final pair = _linkPair ??= await e2ee.linkKeyPair();
      final res = await api.post('auth/vincriptar/start', {
        'device_name': AppState.deviceName,
        'device_type': Platform.isIOS || Platform.isAndroid ? 'phone' : 'other',
        'e2ee_public': await e2ee.linkPublic(pair),
      });
      if (!mounted) return;
      setState(() {
        _id = asInt(res.map['id']);
        _code = asStr(res.map['code']);
        _expiresAt = asDate(res.map['expires_at']);
        _status = asStr(res.map['status'], 'pending');
      });
      _poll?.cancel();
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _refresh() async {
    final code = _code;
    if (code == null) return;
    try {
      final res = await api.get('auth/vincriptar/$code/status');
      final m = res.map;
      final status = asStr(m['status']);
      if (!mounted) return;
      setState(() {
        _status = status;
        _expiresAt = asDate(m['expires_at']) ?? _expiresAt;
      });
      if (status == 'approved' && m['token'] != null && m['user'] != null) {
        _poll?.cancel();
        final state = context.read<AppState>();
        await state.loginWithLink(m, linkPair: _linkPair);
        return;
      }
      if (status == 'expired' || status == 'cancelled') {
        _poll?.cancel();
        if (!mounted) return;
        toast(context, tr('La vinculación se canceló o venció.'), error: true);
      }
    } catch (_) {}
  }

  Future<void> _cancel() async {
    final id = _id;
    final code = _code;
    if (id != null && code != null) {
      try {
        await api.post('auth/vincriptar/cancel', {'id': id, 'code': code});
      } catch (_) {}
    }
    if (mounted) Navigator.maybePop(context);
  }

  int get _left {
    final e = _expiresAt;
    if (e == null) return 0;
    return e.difference(DateTime.now()).inSeconds.clamp(0, 90);
  }

  @override
  Widget build(BuildContext context) {
    final code = _code;
    return Scaffold(
      backgroundColor: Tx.bg,
      body: AuthBackground(
        child: SafeArea(
          child: Column(children: [
            _VinTopBar(onClose: _cancel),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 36),
                children: [
                  _VinHero(
                    title: tr('VINCRIPTAR'),
                    subtitle: tr('Muestra este QR o el código en el dispositivo donde ya iniciaste sesión (Ajustes → VINCRIPTAR).'),
                  ),
                  const SizedBox(height: 22),
                  if (_error != null)
                    ErrorState(error: _error!, onRetry: _start)
                  else if (code == null || _status == 'loading')
                    const Padding(padding: EdgeInsets.all(40), child: Loading())
                  else ...[
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0C0B12),
                          borderRadius: BorderRadius.circular(Tx.radiusLg),
                          border: Border.all(color: Tx.alpha(Tx.cyan, .22)),
                          boxShadow: [
                            BoxShadow(color: Tx.alpha(const Color(0xFF7C3AED), .14), blurRadius: 32),
                          ],
                        ),
                        child: QrImageView(
                          data: payloadForVincode(code),
                          size: MediaQuery.sizeOf(context).width * 0.58,
                          backgroundColor: const Color(0xFF0C0B12),
                          eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: Color(0xFF3CEBFF)),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.circle,
                            color: Color(0xFFE8FAFF),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    GestureDetector(
                      onTap: () async {
                        await Clipboard.setData(ClipboardData(text: code));
                        if (!mounted) return;
                        toast(context, tr('Código copiado.'));
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                        decoration: BoxDecoration(
                          color: Tx.surface1,
                          borderRadius: BorderRadius.circular(Tx.radiusMd),
                          border: Border.all(color: Tx.border),
                        ),
                        child: Column(children: [
                          Text(formatVincodeDisplay(code), textAlign: TextAlign.center, style: Tx.display(26).copyWith(letterSpacing: 6)),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(CupertinoIcons.doc_on_doc, size: 14, color: Tx.subtle),
                              const SizedBox(width: 6),
                              Text(tr('Toca para copiar'), style: Tx.body(12.5, color: Tx.subtle)),
                            ],
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: _left / 90,
                        minHeight: 5,
                        backgroundColor: Tx.surface3,
                        color: _left <= 10 ? Tx.warning : Tx.cyan,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _left <= 0 ? tr('Caducado') : tr('Caduca en {n} s', {'n': _left}),
                      textAlign: TextAlign.center,
                      style: Tx.body(13, color: Tx.muted),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Tx.alpha(Tx.cyan, .08),
                        borderRadius: BorderRadius.circular(Tx.radiusSm),
                        border: Border.all(color: Tx.alpha(Tx.cyan, .18)),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: _status == 'claimed'
                                ? CupertinoActivityIndicator(radius: 8, color: Tx.cyan)
                                : Icon(CupertinoIcons.link, size: 18, color: Tx.cyan),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _status == 'claimed'
                                  ? tr('Esperando confirmación…')
                                  : tr('Esperando a que escaneen tu código…'),
                              style: Tx.body(14, color: Tx.muted, height: 1.3),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_left <= 0 || _status == 'expired') ...[
                      const SizedBox(height: 18),
                      SoftButton(label: tr('Generar otro VINCODE'), expand: true, height: 46, onPressed: _start),
                    ],
                  ],
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _VinTopBar extends StatelessWidget {
  const _VinTopBar({required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
      child: Row(
        children: [
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            onPressed: onClose,
            child: Text(tr('Cerrar'), style: Tx.body(16, weight: FontWeight.w600, color: Tx.accent)),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Tx.alpha(Tx.cyan, .12),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: Tx.alpha(Tx.cyan, .28)),
            ),
            child: Text('VINCRIPTAR', style: Tx.body(11.5, weight: FontWeight.w700, color: Tx.cyan)),
          ),
          const SizedBox(width: 10),
        ],
      ),
    );
  }
}

class _VinHero extends StatelessWidget {
  const _VinHero({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Text(title, textAlign: TextAlign.center, style: Tx.display(30)),
      const SizedBox(height: 10),
      Text(subtitle, textAlign: TextAlign.center, style: Tx.body(15.5, color: Tx.muted, height: 1.35)),
    ]);
  }
}

class _CameraEmpty extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Tx.surface2,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(CupertinoIcons.camera, size: 36, color: Tx.subtle),
            const SizedBox(height: 12),
            Text(tr('Escanea el QR de VINCRIPTAR'), textAlign: TextAlign.center, style: Tx.body(14.5, color: Tx.muted)),
            const SizedBox(height: 4),
            Text(
              tr('Sin cámara disponible. Escribe el código de 8 caracteres abajo.'),
              textAlign: TextAlign.center,
              style: Tx.body(12.5, color: Tx.subtle),
            ),
          ]),
        ),
      ),
    );
  }
}

class _VincodeMaskFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue neu) {
    final raw = neu.text.replaceAll('-', '').toUpperCase();
    if (raw.isEmpty) return const TextEditingValue();
    final buf = StringBuffer();
    for (var i = 0; i < raw.length && i < 8; i++) {
      if (i == 4) buf.write('-');
      buf.write(raw[i]);
    }
    final out = buf.toString();
    return TextEditingValue(text: out, selection: TextSelection.collapsed(offset: out.length));
  }
}

class _ScanFrame extends StatelessWidget {
  const _ScanFrame({required this.child, this.ring, this.flash = false});
  final Widget child;
  final Animation<double>? ring;
  final bool flash;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context).width - 44;
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(fit: StackFit.expand, children: [
          child,
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [Colors.transparent, Tx.alpha(Colors.black, .45)],
                  stops: const [0.55, 1],
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: SizedBox(
                width: size * 0.58,
                height: size * 0.58,
                child: ring == null
                    ? CustomPaint(painter: _ScanRingPainter(progress: 0, staticRing: true))
                    : AnimatedBuilder(
                        animation: ring!,
                        builder: (_, __) => CustomPaint(painter: _ScanRingPainter(progress: ring!.value)),
                      ),
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: SizedBox(
                width: size * 0.62,
                height: size * 0.62,
                child: CustomPaint(painter: _ScanCornerPainter()),
              ),
            ),
          ),
          if (flash) const ColoredBox(color: Color(0x66FFFFFF)),
        ]),
      ),
    );
  }
}

class _ScanCornerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF3CEBFF)
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const len = 22.0;
    final w = size.width;
    final h = size.height;
    void corner(double x, double y, bool left, bool top) {
      final dx = left ? 1.0 : -1.0;
      final dy = top ? 1.0 : -1.0;
      canvas.drawLine(Offset(x, y), Offset(x + dx * len, y), paint);
      canvas.drawLine(Offset(x, y), Offset(x, y + dy * len), paint);
    }
    corner(0, 0, true, true);
    corner(w, 0, false, true);
    corner(0, h, true, false);
    corner(w, h, false, false);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ScanRingPainter extends CustomPainter {
  _ScanRingPainter({required this.progress, this.staticRing = false});
  final double progress;
  final bool staticRing;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide / 2;
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = const Color(0x7369DCFF);
    canvas.drawCircle(c, r, base);
    if (staticRing) return;
    final sweep = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: const [Color(0x0037E6FF), Color(0xE637E6FF), Color(0x008B5CF6)],
        transform: GradientRotation(progress * math.pi * 2),
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, math.pi * 1.35, false, sweep);
  }

  @override
  bool shouldRepaint(covariant _ScanRingPainter old) => old.progress != progress || old.staticRing != staticRing;
}
