import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../widgets/emoji_picker.dart';
import '../../widgets/gif_picker.dart';
import '../../widgets/story_layers.dart' show filtered, storyFilterNames;
import '../../widgets/emoji_text.dart';

/// Lado en píxeles de la foto de perfil exportada (el servidor la deja en 400 × 400).
const _exportSide = 800.0;

/// Edita la foto de perfil antes de subirla: encuadre cuadrado (mover, acercar, girar), filtros, texto, emojis y
/// stickers. Devuelve la ruta del PNG cuadrado o null si se canceló.
Future<String?> editAvatar(BuildContext context, String path) =>
    push<String>(context, AvatarEditorScreen(path: path), fullscreen: true);

const _fonts = <(String, String)>[
  ('Inter', 'Clásica'),
  ('Bebas Neue', 'Fuerte'),
  ('Pacifico', 'Script'),
  ('Permanent Marker', 'Marcador'),
  ('Caveat', 'A mano'),
  ('Lobster', 'Retro'),
];

const _colors = <Color>[
  Colors.white,
  Colors.black,
  Color(0xFFF43F5E),
  Color(0xFFF97316),
  Color(0xFFFACC15),
  Color(0xFF22C55E),
  Color(0xFF22D3EE),
  Color(0xFF3B82F6),
  Color(0xFF8B5CF6),
  Color(0xFFEC4899),
];

TextStyle _font(String family, double size, Color color) {
  try {
    return GoogleFonts.getFont(family, fontSize: size, color: color, fontWeight: FontWeight.w700, height: 1.15);
  } catch (_) {
    return TextStyle(fontSize: size, color: color, fontWeight: FontWeight.w700, height: 1.15);
  }
}

class _Layer {
  _Layer.text(this.text, this.font, this.color) : kind = 'text', gif = null;
  _Layer.emoji(this.text) : kind = 'emoji', font = '', color = Colors.white, gif = null;
  _Layer.sticker(Gif this.gif) : kind = 'sticker', text = '', font = '', color = Colors.white;

  final String kind;
  String text;
  String font;
  Color color;
  final Gif? gif;
  Offset pos = const Offset(.5, .5);
  double scale = 1;
  double rotation = 0;
}

enum _Panel { crop, filter }

class AvatarEditorScreen extends StatefulWidget {
  const AvatarEditorScreen({super.key, required this.path});

  final String path;

  @override
  State<AvatarEditorScreen> createState() => _AvatarEditorScreenState();
}

class _AvatarEditorScreenState extends State<AvatarEditorScreen> {
  final _boundary = GlobalKey();
  final _textInput = EmojiEditingController();
  final List<_Layer> _layers = [];

  Size? _natural;
  _Panel _panel = _Panel.crop;
  String? _filter;
  int _turns = 0;
  double _zoom = 1;

  /// Desplazamiento del centro de la foto respecto al centro del cuadro, en fracción del lado del cuadro.
  Offset _offset = Offset.zero;
  double _baseZoom = 1;

  _Layer? _dragging;
  bool _overTrash = false;
  double _baseScale = 1;
  double _baseRotation = 0;

  bool _texting = false;
  _Layer? _editing;
  String _textFont = _fonts.first.$1;
  Color _textColor = Colors.white;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _measure();
  }

  @override
  void dispose() {
    _textInput.dispose();
    super.dispose();
  }

  Future<void> _measure() async {
    try {
      final image = await decodeImageFromList(await File(widget.path).readAsBytes());
      if (mounted) setState(() => _natural = Size(image.width.toDouble(), image.height.toDouble()));
      image.dispose();
    } catch (_) {
      if (mounted) setState(() => _natural = const Size(1, 1));
    }
  }

  /// Tamaño de la foto (ya girada) dentro de un cuadro de lado [side]: siempre lo cubre entero.
  Size _photoSize(double side) {
    final n = _natural ?? const Size(1, 1);
    final w = _turns.isOdd ? n.height : n.width;
    final h = _turns.isOdd ? n.width : n.height;
    final cover = side / math.min(w, h) * _zoom;
    return Size(w * cover, h * cover);
  }

  Offset _clamp(Offset o, double side) {
    final p = _photoSize(side);
    final mx = (p.width - side) / 2 / side;
    final my = (p.height - side) / 2 / side;
    return Offset(o.dx.clamp(-mx, mx), o.dy.clamp(-my, my));
  }

  void _rotate() => setState(() {
        _turns = (_turns + 1) % 4;
        _offset = Offset.zero;
      });

  void _reset() => setState(() {
        _turns = 0;
        _zoom = 1;
        _offset = Offset.zero;
      });

  // ---- Texto, emojis y stickers ----

  void _openText([_Layer? layer]) {
    setState(() {
      _editing = layer;
      _textInput.text = layer?.text ?? '';
      _textFont = layer?.font ?? _textFont;
      _textColor = layer?.color ?? _textColor;
      _texting = true;
    });
  }

  void _closeText() {
    final text = _textInput.text.trim();
    setState(() {
      final layer = _editing;
      if (layer != null) {
        if (text.isEmpty) {
          _layers.remove(layer);
        } else {
          layer
            ..text = text
            ..font = _textFont
            ..color = _textColor;
        }
      } else if (text.isNotEmpty) {
        _layers.add(_Layer.text(text, _textFont, _textColor));
      }
      _editing = null;
      _texting = false;
    });
  }

  Future<void> _addEmoji() async {
    final emoji = await pickEmoji(context, dark: true);
    if (emoji != null && mounted) setState(() => _layers.add(_Layer.emoji(emoji)));
  }

  Future<void> _addSticker() async {
    final gif = await pickGif(context, kind: 'sticker');
    if (gif != null && mounted) setState(() => _layers.add(_Layer.sticker(gif)));
  }

  // ---- Exportar ----

  Future<void> _done() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final boundary = _boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: _exportSide / boundary.size.width);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw Exception('png');
      final dir = await getTemporaryDirectory();
      final out = File('${dir.path}/avatar_${DateTime.now().millisecondsSinceEpoch}.png');
      await out.writeAsBytes(data.buffer.asUint8List(), flush: true);
      if (mounted) Navigator.of(context).pop(out.path);
    } catch (_) {
      if (!mounted) return;
      setState(() => _exporting = false);
      toast(context, tr('No se pudo preparar la foto editada.'), error: true);
    }
  }

  // ---- Interfaz ----

  Widget _layerView(_Layer l) {
    switch (l.kind) {
      case 'emoji':
        return TxEmojiText(l.text, style: const TextStyle(fontSize: 56));
      case 'sticker':
        final g = l.gif!;
        return SizedBox(width: 120, height: 120 / g.aspect, child: Image.network(g.url, fit: BoxFit.contain, gaplessPlayback: true));
      default:
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: TxEmojiText(
            l.text,
            textAlign: TextAlign.center,
            style: _font(l.font, 28, l.color).copyWith(shadows: const [Shadow(blurRadius: 6, color: Colors.black45)]),
          ),
        );
    }
  }

  Widget _photo(double side) {
    final p = _photoSize(side);
    final o = _clamp(_offset, side);
    return Positioned(
      left: side / 2 + o.dx * side - p.width / 2,
      top: side / 2 + o.dy * side - p.height / 2,
      width: p.width,
      height: p.height,
      child: filtered(_filter, RotatedBox(quarterTurns: _turns, child: Image.file(File(widget.path), fit: BoxFit.fill))),
    );
  }

  Widget _canvas(double side) {
    return RepaintBoundary(
      key: _boundary,
      child: SizedBox.square(
        dimension: side,
        child: Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned.fill(child: ColoredBox(color: Colors.black)),
          _photo(side),
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: (_) => _baseZoom = _zoom,
              onScaleUpdate: (d) => setState(() {
                _zoom = (_baseZoom * d.scale).clamp(1.0, 5.0);
                _offset = _clamp(_offset + d.focalPointDelta / side, side);
              }),
            ),
          ),
          for (final l in _layers)
            Positioned(
              left: l.pos.dx * side,
              top: l.pos.dy * side,
              child: FractionalTranslation(
                translation: const Offset(-.5, -.5),
                child: GestureDetector(
                  onTap: l.kind == 'text' ? () => _openText(l) : null,
                  onScaleStart: (_) {
                    _baseScale = l.scale;
                    _baseRotation = l.rotation;
                    setState(() => _dragging = l);
                  },
                  onScaleUpdate: (d) => setState(() {
                    l.pos = Offset(
                      (l.pos.dx + d.focalPointDelta.dx / side).clamp(0.0, 1.0),
                      (l.pos.dy + d.focalPointDelta.dy / side).clamp(0.0, 1.0),
                    );
                    l.scale = (_baseScale * d.scale).clamp(.3, 5.0);
                    l.rotation = _baseRotation + d.rotation;
                    _overTrash = l.pos.dy > .88 && (l.pos.dx - .5).abs() < .2;
                  }),
                  onScaleEnd: (_) => setState(() {
                    if (_overTrash) {
                      _layers.remove(l);
                      HapticFeedback.mediumImpact();
                    }
                    _dragging = null;
                    _overTrash = false;
                  }),
                  child: Transform.rotate(angle: l.rotation, child: Transform.scale(scale: l.scale, child: _layerView(l))),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _tool(IconData icon, String label, VoidCallback onTap, {bool active = false}) => Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                gradient: active ? Tx.brand : null,
                color: active ? null : const Color(0xFF27272A),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 21, color: Colors.white),
            ),
            const SizedBox(height: 6),
            Text(label, style: TxDark.body(11.5, weight: FontWeight.w600, color: active ? Colors.white : const Color(0xFFA1A1AA))),
          ]),
        ),
      );

  Widget _cropPanel() => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _chip(CupertinoIcons.rotate_right, tr('Girar'), _rotate),
        const SizedBox(width: 10),
        _chip(CupertinoIcons.arrow_counterclockwise, tr('Restablecer'), _reset),
      ]);

  Widget _chip(IconData icon, String label, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: const Color(0xFF27272A),
            borderRadius: BorderRadius.circular(Tx.radiusMd),
            border: Border.all(color: const Color(0xFF3F3F46)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: Colors.white),
            const SizedBox(width: 8),
            Text(label, style: TxDark.body(13.5, weight: FontWeight.w600, color: Colors.white)),
          ]),
        ),
      );

  Widget _filterPanel() {
    final filters = <(String?, String)>[(null, tr('Original')), ...storyFilterNames.entries.map((e) => (e.key, e.value))];
    return SizedBox(
      height: 92,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final f in filters)
            GestureDetector(
              onTap: () => setState(() => _filter = f.$1),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Column(children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      gradient: _filter == f.$1 ? Tx.brand : null,
                      shape: BoxShape.circle,
                    ),
                    child: ClipOval(
                      child: SizedBox.square(
                        dimension: 58,
                        child: filtered(
                          f.$1,
                          RotatedBox(
                            quarterTurns: _turns,
                            child: Image.file(File(widget.path), fit: BoxFit.cover, cacheWidth: 180, gaplessPlayback: true),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(f.$2,
                      style: TxDark.body(11.5,
                          weight: FontWeight.w600, color: _filter == f.$1 ? Colors.white : const Color(0xFFA1A1AA))),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _textEditor() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withAlpha(180),
        child: SafeArea(
          child: Column(children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _closeText,
                child: Text(tr('Listo'), style: TxDark.body(16, weight: FontWeight.w700, color: Colors.white)),
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: IntrinsicWidth(
                    child: TextField(
                      controller: _textInput,
                      autofocus: true,
                      maxLines: null,
                      maxLength: 80,
                      textAlign: TextAlign.center,
                      cursorColor: Colors.white,
                      style: _font(_textFont, 30, _textColor),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        counterText: '',
                        isCollapsed: true,
                        hintText: tr('Escribe…'),
                        hintStyle: _font(_textFont, 30, Colors.white54),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final f in _fonts)
                    GestureDetector(
                      onTap: () => setState(() => _textFont = f.$1),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _textFont == f.$1 ? Colors.white : Colors.white.withAlpha(30),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(tr(f.$2), style: _font(f.$1, 15, _textFont == f.$1 ? Colors.black : Colors.white)),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                children: [
                  for (final c in _colors)
                    GestureDetector(
                      onTap: () => setState(() => _textColor = c),
                      child: Container(
                        width: 30,
                        height: 30,
                        margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: c == _textColor ? 3 : 1.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(height: MediaQuery.viewInsetsOf(context).bottom + 8),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return TxDark.scope(
      context,
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: Tx.immersive,
        child: Scaffold(
          backgroundColor: Colors.black,
          resizeToAvoidBottomInset: false,
          body: Stack(children: [
            SafeArea(
              child: Column(children: [
                SizedBox(
                  height: 52,
                  child: Row(children: [
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      onPressed: _exporting ? null : () => Navigator.of(context).pop(),
                      child: Text(tr('Cancelar'), style: TxDark.body(16, color: Colors.white)),
                    ),
                    Expanded(
                      child: Text(tr('Foto de perfil'),
                          textAlign: TextAlign.center, style: TxDark.display(17, weight: FontWeight.w700, color: Colors.white)),
                    ),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      onPressed: _natural == null || _exporting ? null : _done,
                      child: _exporting
                          ? const CupertinoActivityIndicator(color: Colors.white)
                          : Text(tr('Listo'), style: TxDark.body(16, weight: FontWeight.w700, color: Tx.cyan)),
                    ),
                  ]),
                ),
                Expanded(
                  child: _natural == null
                      ? const Center(child: CupertinoActivityIndicator(color: Colors.white))
                      : LayoutBuilder(builder: (context, box) {
                          final side = math.min(box.maxWidth - 24, box.maxHeight - 24);
                          return Center(
                            child: SizedBox.square(
                              dimension: side,
                              child: Stack(children: [
                                _canvas(side),
                                IgnorePointer(child: CustomPaint(size: Size.square(side), painter: _CircleGuide())),
                              ]),
                            ),
                          );
                        }),
                ),
                SizedBox(
                  height: 34,
                  child: Center(
                    child: _dragging != null
                        ? AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: _overTrash ? 34 : 30,
                            height: _overTrash ? 34 : 30,
                            decoration: BoxDecoration(color: _overTrash ? Tx.danger : Colors.white24, shape: BoxShape.circle),
                            child: const Icon(CupertinoIcons.trash, color: Colors.white, size: 16),
                          )
                        : Text(
                            tr('Mueve y pellizca la foto para encuadrarla. El círculo es lo que se verá en tu perfil.'),
                            textAlign: TextAlign.center,
                            style: TxDark.body(12, color: const Color(0xFFA1A1AA)),
                          ),
                  ),
                ),
                SizedBox(height: 96, child: Center(child: _panel == _Panel.crop ? _cropPanel() : _filterPanel())),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
                  child: Row(children: [
                    _tool(CupertinoIcons.crop, tr('Recortar'), () => setState(() => _panel = _Panel.crop), active: _panel == _Panel.crop),
                    _tool(CupertinoIcons.color_filter, tr('Filtros'), () => setState(() => _panel = _Panel.filter),
                        active: _panel == _Panel.filter),
                    _tool(CupertinoIcons.textformat, tr('Texto'), () => _openText()),
                    _tool(CupertinoIcons.smiley, tr('Emoji'), _addEmoji),
                    _tool(CupertinoIcons.sparkles, tr('Stickers'), _addSticker),
                  ]),
                ),
              ]),
            ),
            if (_texting) _textEditor(),
          ]),
        ),
      ),
    );
  }
}

/// Oscurece las esquinas fuera del círculo de la foto de perfil (solo guía: no se exporta).
class _CircleGuide extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final circle = Path()..addOval(rect.deflate(1));
    final mask = Path.combine(PathOperation.difference, Path()..addRect(rect), circle);
    canvas.drawPath(mask, Paint()..color = Colors.black.withAlpha(140));
    canvas.drawOval(
      rect.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withAlpha(200),
    );
  }

  @override
  bool shouldRepaint(_CircleGuide old) => false;
}
