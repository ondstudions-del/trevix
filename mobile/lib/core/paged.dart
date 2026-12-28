import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'api.dart';

/// Lista paginada con meta.next ({before:N} o {page:N}). Ignora respuestas viejas tras un refresco.
class Paged<T> extends ChangeNotifier {
  Paged(this.path, this.parse,
      {Map<String, dynamic>? query, this.onMeta, this.reshuffleOnRefresh = false, this.onFirstPage, this.smooth = false, this.keepCached})
      : query = query ?? {};

  /// Para el feed: carga la siguiente página sin reconstruir al empezar y encadena páginas casi vacías.
  final bool smooth;

  /// Si es true cuando llega la primera página, se conservan los datos en caché y lo nuevo queda en espera.
  final bool Function()? keepCached;

  ApiResponse? _held;
  List<T> _heldItems = const [];

  /// Elementos nuevos que esperan a que el usuario los pida.
  int heldCount = 0;
  bool get hasHeld => _held != null;

  void showHeld() {
    final res = _held;
    if (res == null) return;
    _generation++;
    loading = false;
    error = null;
    final fresh = _heldItems;
    _held = null;
    _heldItems = const [];
    heldCount = 0;
    pageStart = 0;
    items
      ..clear()
      ..addAll(fresh);
    _apply(res);
    notifyListeners();
  }

  /// Datos crudos de la primera página, para guardarlos en caché.
  final void Function(List<Map<String, dynamic>> raw)? onFirstPage;

  /// Se muestran datos guardados mientras llega la primera página.
  bool fromCache = false;

  void seed(List<Map<String, dynamic>> raw) {
    if (loaded || items.isNotEmpty || raw.isEmpty) return;
    items.addAll(raw.map(parse));
    fromCache = true;
    notifyListeners();
  }

  final String path;
  final T Function(Json) parse;
  Map<String, dynamic> query;
  final void Function(Map<String, dynamic> meta)? onMeta;

  /// En «Para ti»: cada refresco/precarga envía una semilla nueva; el servidor mantiene el algoritmo con orden aleatorio de sesión.
  final bool reshuffleOnRefresh;

  final List<T> items = [];
  Map<String, dynamic>? _next;
  bool loading = false;
  bool loaded = false;
  bool isPrivate = false;
  Object? error;
  int _generation = 0;
  Map<String, dynamic> meta = {};

  /// Índice del primer elemento de la última página recibida (para ubicar lo que trae su meta).
  int pageStart = 0;

  bool get hasMore => _next != null;
  bool get isEmpty => loaded && items.isEmpty;

  Future<void> refresh() async {
    final gen = ++_generation;
    loading = true;
    error = null;
    _held = null;
    _heldItems = const [];
    heldCount = 0;
    final int? refreshSeed = reshuffleOnRefresh ? Random().nextInt(999999) + 1 : null;
    if (refreshSeed != null) {
      query = {...query, 'seed': refreshSeed};
    }
    notifyListeners();
    try {
      final res = await api.get(path, {
        ...query,
        if (refreshSeed != null) 'refresh': '1',
      });
      if (gen != _generation) return;
      pageStart = 0;
      final raw = res.list;
      final fresh = raw.map(parse).toList();
      final hold = fromCache && fresh.isNotEmpty && (keepCached?.call() ?? false);
      fromCache = false;
      onFirstPage?.call(raw);
      if (hold) {
        final seen = {for (final item in items) if (item is Post) item.id};
        final added = fresh.where((item) => item is! Post || !seen.contains(item.id)).length;
        if (added > 0) {
          _held = res;
          _heldItems = fresh;
          heldCount = added;
        }
        // Se sigue paginando desde la respuesta nueva; los repetidos se descartan.
        meta = res.meta;
        _next = res.next;
        isPrivate = asBool(res.meta['private']);
      } else {
        items
          ..clear()
          ..addAll(fresh);
        _apply(res);
      }
    } catch (e) {
      if (gen != _generation) return;
      if (_offline(e) && items.isNotEmpty) {
        error = null;
      } else if (_offline(e)) {
        error = null;
      } else {
        error = e;
      }
    }
    loading = false;
    loaded = true;
    notifyListeners();
  }

  static bool _offline(Object e) => e is ApiException && e.status == 0;

  Future<void> loadMore() async {
    final next = _next;
    if (loading || next == null || error != null) return;
    final gen = _generation;
    loading = true;
    if (!smooth) notifyListeners();
    try {
      var cursor = next;
      var added = 0;
      for (var round = 0; round < 4; round++) {
        final res = await api.get(path, {...query, ...cursor});
        if (gen != _generation) return;
        pageStart = items.length;
        final page = res.list.map(parse).toList();
        final received = page.length;
        // «Para ti» se ordena por intereses que cambian mientras se navega: no se repite una publicación ya cargada.
        if (page.isNotEmpty && page.first is Post) {
          final seen = {for (final item in items) (item as Post).id};
          page.removeWhere((item) => seen.contains((item as Post).id));
        }
        items.addAll(page);
        added += page.length;
        _apply(res);
        final following = _next;
        if (!smooth || following == null || received == 0 || added >= 5 || page.length == received) break;
        cursor = following;
      }
    } catch (e) {
      if (gen != _generation) return;
      error = e;
    }
    loading = false;
    notifyListeners();
  }

  void _apply(ApiResponse res) {
    meta = res.meta;
    _next = res.next;
    isPrivate = asBool(res.meta['private']);
    onMeta?.call(res.meta);
  }

  void retry() {
    if (items.isEmpty) {
      refresh();
    } else {
      error = null;
      loadMore();
    }
  }

  void remove(bool Function(T) test) {
    items.removeWhere(test);
    notifyListeners();
  }

  void insert(T item) {
    items.insert(0, item);
    notifyListeners();
  }

  void changed() => notifyListeners();
}
