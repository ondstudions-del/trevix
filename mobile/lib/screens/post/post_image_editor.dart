import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/appearance.dart';
import '../../core/haptics.dart';
import '../../core/i18n.dart';
import '../../core/nav.dart';
import '../../core/post_image_edit.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/liquid_glass.dart';

typedef PostImageResult = ({PostImageEdit edit, String path});

/// Editor sencillo de una imagen del compositor: GIF o estática y su dirección.
class PostImageEditor extends StatefulWidget {
  const PostImageEditor({super.key, required this.edit, required this.maxBytes});

  final PostImageEdit edit;
  final int maxBytes;

  @override
  State<PostImageEditor> createState() => _PostImageEditorState();
}

class _PostImageEditorState extends State<PostImageEditor> {
  late final PostImageEdit _edit = widget.edit.copy();
  ui.Image? _firstFrame;
  bool _saving = false;

  bool get _stillFromGif => PostImageEdit.isGif(_edit.still);

  @override
  void initState() {
    super.initState();
    if (_stillFromGif) _loadFirstFrame();
  }

  Future<void> _loadFirstFrame() async {
    try {
      final codec = await ui.instantiateImageCodec(await File(_edit.still).readAsBytes());
      final frame = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!mounted) {
        frame.dispose();
        return;
      }
      setState(() => _firstFrame = frame);
    } catch (_) {}
  }

  @override
  void dispose() {
    _firstFrame?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_edit.animated == widget.edit.animated && _edit.turns == widget.edit.turns) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    try {
      final path = await _edit.render(maxBytes: widget.maxBytes);
      if (mounted) Navigator.pop<PostImageResult>(context, (edit: _edit, path: path));
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, tr('No pudimos guardar los cambios de la imagen.'), error: true);
    }
  }

  Widget _preview() {
    final Widget image;
    if (!_edit.animated && _stillFromGif) {
      final frame = _firstFrame;
      image = frame == null ? const CupertinoActivityIndicator(color: Colors.white) : RawImage(image: frame, fit: BoxFit.contain);
    } else {
      image = Image.file(File(_edit.source), key: ValueKey(_edit.source), fit: BoxFit.contain, gaplessPlayback: true);
    }
    return AnimatedSwitcher(
      duration: Appearance.motionReduced(context) ? Duration.zero : const Duration(milliseconds: 200),
      child: RotatedBox(
        key: ValueKey((_edit.turns, _edit.animated)),
        quarterTurns: _edit.turns,
        child: ClipRRect(borderRadius: BorderRadius.circular(Tx.radiusMd), child: image),
      ),
    );
  }

  Widget _option({required String label, required IconData icon, required bool selected, required VoidCallback onTap}) {
    final radius = BorderRadius.circular(Tx.radiusMd);
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: LiquidGlassPress(
          compress: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _saving
                ? null
                : () {
                    TxHaptic.tap();
                    setState(onTap);
                  },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              decoration: BoxDecoration(
                gradient: selected ? Tx.brand : null,
                color: selected ? null : TxDark.surface3,
                borderRadius: radius,
                border: Border.all(color: selected ? Colors.transparent : TxDark.borderStrong),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 20, color: selected ? Colors.white : TxDark.muted),
                const SizedBox(height: 4),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TxDark.body(12.5, weight: FontWeight.w600, color: selected ? Colors.white : TxDark.muted)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> options) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TxDark.body(13, weight: FontWeight.w600, color: TxDark.muted)),
          const SizedBox(height: 8),
          Row(children: [
            for (var i = 0; i < options.length; i++) ...[if (i > 0) const SizedBox(width: 8), options[i]],
          ]),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    Widget direction(int turns, String label, IconData icon) =>
        _option(label: label, icon: icon, selected: _edit.turns == turns, onTap: () => _edit.turns = turns);
    return TxDark.scope(
      context,
      PopScope(
        canPop: !_saving,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
                child: Row(children: [
                  IconButton(
                    tooltip: tr('Cerrar'),
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: const Icon(CupertinoIcons.xmark, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 4),
                  Text(tr('Editar imagen'), style: TxDark.display(18)),
                ]),
              ),
              Expanded(child: Padding(padding: const EdgeInsets.all(16), child: Center(child: _preview()))),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (_edit.canAnimate)
                    _section(tr('Animación'), [
                      _option(label: 'GIF', icon: CupertinoIcons.play_circle, selected: _edit.animated, onTap: () => _edit.animated = true),
                      _option(label: tr('Estática'), icon: CupertinoIcons.photo, selected: !_edit.animated, onTap: () => _edit.animated = false),
                    ]),
                  _section(tr('Dirección'), [
                    direction(3, tr('Izquierda'), CupertinoIcons.arrow_left),
                    direction(0, tr('Arriba'), CupertinoIcons.arrow_up),
                    direction(2, tr('Abajo'), CupertinoIcons.arrow_down),
                    direction(1, tr('Derecha'), CupertinoIcons.arrow_right),
                  ]),
                  GradientButton(label: tr('Listo'), loading: _saving, onPressed: _save),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
