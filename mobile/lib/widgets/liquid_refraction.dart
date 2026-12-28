import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Marca las superficies que ya están dentro de otro cristal.
class LiquidGlassScope extends InheritedWidget {
  const LiquidGlassScope({super.key, required super.child});

  static bool nested(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiquidGlassScope>() != null;

  @override
  bool updateShouldNotify(LiquidGlassScope oldWidget) => false;
}

/// Intensidad del toque sobre un cristal, para que la lente responda al dedo.
class LiquidPressScope extends InheritedWidget {
  const LiquidPressScope({super.key, required this.press, required super.child});

  final Animation<double> press;

  static Animation<double>? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<LiquidPressScope>()?.press;

  @override
  bool updateShouldNotify(LiquidPressScope oldWidget) => oldWidget.press != press;
}

/// Curva el contenido que pasa por detrás del cristal. Sin Impeller usa [fallback].
class LiquidRefraction extends StatefulWidget {
  const LiquidRefraction({
    super.key,
    required this.radius,
    required this.fallback,
    required this.child,
    this.enabled = true,
  });

  final BorderRadius radius;
  final ui.ImageFilter fallback;
  final Widget child;
  final bool enabled;

  /// Carga el shader al arrancar para que el primer cristal no salte.
  static Future<void> preload() => _LiquidRefractionState.preload();

  @override
  State<LiquidRefraction> createState() => _LiquidRefractionState();
}

class _LiquidRefractionState extends State<LiquidRefraction> {
  static ui.FragmentProgram? _program;
  static Future<void>? _loading;
  ui.FragmentShader? _shader;

  static bool get _supported {
    try {
      return ui.ImageFilter.isShaderFilterSupported;
    } catch (_) {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _load();
  }

  @override
  void didUpdateWidget(covariant LiquidRefraction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && _shader == null) _load();
  }

  static Future<void> preload() {
    if (!_supported) return Future.value();
    return _loading ??= () async {
      try {
        _program =
            await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
      } catch (e) {
        debugPrint('LiquidRefraction: $e');
      }
    }();
  }

  void _load() {
    if (!_supported) return;
    final ready = _program;
    if (ready != null) {
      _shader ??= ready.fragmentShader();
      return;
    }
    preload().then((_) {
      final program = _program;
      if (!mounted || program == null || _shader != null) return;
      setState(() => _shader = program.fragmentShader());
    });
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (!widget.enabled || shader == null || LiquidGlassScope.nested(context)) {
      if (LiquidGlassScope.nested(context)) return BackdropFilter(filter: widget.fallback, child: widget.child);
      return BackdropFilter.grouped(filter: widget.fallback, child: widget.child);
    }
    return _RefractionFilter(
      group: BackdropGroup.of(context)?.backdropKey,
      shader: shader,
      radius: widget.radius,
      dpr: MediaQuery.devicePixelRatioOf(context),
      press: LiquidPressScope.of(context),
      child: widget.child,
    );
  }
}

class _RefractionFilter extends SingleChildRenderObjectWidget {
  const _RefractionFilter({
    required this.shader,
    required this.radius,
    required this.dpr,
    required this.press,
    required this.group,
    required super.child,
  });

  final BackdropKey? group;
  final ui.FragmentShader shader;
  final BorderRadius radius;
  final double dpr;
  final Animation<double>? press;

  @override
  _RenderRefraction createRenderObject(BuildContext context) =>
      _RenderRefraction(shader, radius, dpr, press)..group = group;

  @override
  void updateRenderObject(
      BuildContext context, _RenderRefraction renderObject) {
    renderObject.group = group;
    renderObject.update(shader, radius, dpr, press);
  }
}

class _RefractionLayer extends ContainerLayer {
  _RefractionLayer(this.render);

  final _RenderRefraction render;
  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    render.sync();
    // El filtro copia los uniformes al crearse; se renueva para seguir la posición actual.
    final filter = ui.ImageFilter.shader(render._shader,
        filterQuality: FilterQuality.medium);
    engineLayer = builder.pushBackdropFilter(
      filter,
      oldLayer: engineLayer as ui.BackdropFilterEngineLayer?,
      // Espacio propio de identificadores para no chocar con los de Flutter.
      backdropId: render.group == null ? null : (1 << 40) + identityHashCode(render.group),
    );
    addChildrenToScene(builder);
    builder.pop();
  }
}

class _RenderRefraction extends RenderProxyBox {
  _RenderRefraction(this._shader, this._radius, this._dpr, this._press);

  BackdropKey? group;
  ui.FragmentShader _shader;
  BorderRadius _radius;
  double _dpr;
  Animation<double>? _press;

  void update(ui.FragmentShader shader, BorderRadius radius, double dpr, Animation<double>? press) {
    _shader = shader;
    _radius = radius;
    _dpr = dpr;
    if (press != _press) {
      if (attached) _press?.removeListener(markNeedsPaint);
      _press = press;
      if (attached) _press?.addListener(markNeedsPaint);
    }
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _press?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _press?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  void sync() {
    if (!attached || !hasSize) return;
    final rect =
        MatrixUtils.transformRect(getTransformTo(null), Offset.zero & size);
    final scale = size.width > 0 ? rect.width / size.width : 1.0;
    final k = _dpr * scale;
    final half = math.min(rect.width, rect.height) * _dpr / 2;
    double r(Radius value) => (value.x * k).clamp(0.0, half).toDouble();
    final press = (_press?.value ?? 0).clamp(0.0, 1.2);
    final bezel = math.min((16.0 + 4 * press) * k, half * .8);
    final values = <double>[
      rect.left * _dpr,
      rect.top * _dpr,
      rect.width * _dpr,
      rect.height * _dpr,
      r(_radius.topLeft),
      r(_radius.topRight),
      r(_radius.bottomRight),
      r(_radius.bottomLeft),
      bezel,
      bezel * (1.0 + .35 * press),
      1.1 * _dpr,
      _dpr,
      press.toDouble(),
    ];
    for (var i = 0; i < values.length; i++) {
      _shader.setFloat(i + 2, values[i]);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) {
      layer = null;
      return;
    }
    if (layer is! _RefractionLayer) layer = _RefractionLayer(this);
    sync();
    context.pushLayer(layer! as _RefractionLayer, super.paint, offset);
  }
}
