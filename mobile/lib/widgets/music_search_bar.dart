import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/catalog.dart';
import '../core/i18n.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import 'common.dart';

/// Fuentes del catálogo de música que acepta `music/browse?source=`.
Map<String, String> get musicSources => {
      'all': tr('Todo'),
      'trevix': 'TREVIX',
      'audius': 'Audius',
      'freetouse': 'Free To Use',
      'original': tr('Sonidos'),
    };

/// Búsquedas recientes de música (las últimas 8, sin repetir).
class MusicRecentSearches {
  MusicRecentSearches._();

  static const _key = 'music_recent_searches';
  static const _max = 8;

  static Future<List<String>> load() async => (await SharedPreferences.getInstance()).getStringList(_key) ?? const [];

  static Future<void> add(String q) async {
    final term = q.trim();
    if (term.length < 2) return;
    final prefs = await SharedPreferences.getInstance();
    final list = [term, ...(prefs.getStringList(_key) ?? const <String>[]).where((e) => e.toLowerCase() != term.toLowerCase())];
    await prefs.setStringList(_key, list.take(_max).toList());
  }

  static Future<void> remove(String q) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, (prefs.getStringList(_key) ?? const <String>[]).where((e) => e != q).toList());
  }

  static Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_key);
}

/// Estado de la búsqueda de música: texto, fuente y género.
class MusicQuery {
  const MusicQuery({this.term = '', this.source = 'all', this.genre});

  final String term;
  final String source;
  final String? genre;

  Map<String, String> toQuery({String sortWhenEmpty = 'popular', String sortWhenTerm = 'recent'}) => {
        'sort': term.isEmpty ? sortWhenEmpty : sortWhenTerm,
        if (term.isNotEmpty) 'q': term,
        if (source != 'all') 'source': source,
        if (genre != null) 'genre': genre!,
      };
}

/// Campo de búsqueda con limpiar, chips de fuente (Todo, TREVIX, Audius, Free To Use, Sonidos), chips de género
/// y búsquedas recientes cuando el campo está enfocado y vacío.
class MusicSearchBar extends StatefulWidget {
  const MusicSearchBar({super.key, required this.onChanged, this.showGenres = true, this.hint});

  final ValueChanged<MusicQuery> onChanged;
  final bool showGenres;
  final String? hint;

  @override
  State<MusicSearchBar> createState() => _MusicSearchBarState();
}

class _MusicSearchBarState extends State<MusicSearchBar> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  String _source = 'all';
  String? _genre;
  List<String> _recent = const [];

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    unawaited(_loadRecent());
  }

  Future<void> _loadRecent() async {
    final r = await MusicRecentSearches.load();
    if (mounted) setState(() => _recent = r);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _emit() => widget.onChanged(MusicQuery(term: _text.text.trim(), source: _source, genre: _genre));

  void _onText(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 380), () {
      _emit();
      if (_text.text.trim().length >= 2) {
        unawaited(MusicRecentSearches.add(_text.text).then((_) => _loadRecent()));
      }
    });
  }

  void _useRecent(String q) {
    _text.text = q;
    _text.selection = TextSelection.collapsed(offset: q.length);
    _focus.unfocus();
    setState(() {});
    _emit();
  }

  void _clear() {
    _text.clear();
    setState(() {});
    _emit();
  }

  Widget _chips<T>(Map<T, String> items, T selected, ValueChanged<T> onTap, {IconData? Function(T)? icon}) => SizedBox(
        height: 40,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          children: [
            for (final e in items.entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: PillChip(label: e.value, icon: icon?.call(e.key), selected: e.key == selected, onTap: () => onTap(e.key)),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final showRecent = _focus.hasFocus && _text.text.trim().isEmpty && _recent.isNotEmpty;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          controller: _text,
          focusNode: _focus,
          onChanged: _onText,
          onSubmitted: (q) {
            _debounce?.cancel();
            _emit();
            unawaited(MusicRecentSearches.add(q).then((_) => _loadRecent()));
          },
          textInputAction: TextInputAction.search,
          style: Tx.body(15),
          decoration: fieldDecoration(
            widget.hint ?? tr('Canción, artista o género'),
            prefix: Icon(CupertinoIcons.search, color: Tx.subtle, size: 20),
            suffix: _text.text.isEmpty
                ? null
                : IconButton(
                    onPressed: _clear,
                    icon: Icon(CupertinoIcons.xmark_circle_fill, color: Tx.subtle, size: 18),
                  ),
          ),
        ),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: showRecent
            ? Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text(tr('Búsquedas recientes'), style: Tx.body(13, weight: FontWeight.w700, color: Tx.muted))),
                    GestureDetector(
                      onTap: () async {
                        await MusicRecentSearches.clear();
                        await _loadRecent();
                      },
                      child: Text(tr('Borrar'), style: Tx.body(13, weight: FontWeight.w600, color: Tx.accent)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final r in _recent)
                      GestureDetector(
                        onTap: () => _useRecent(r),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                          decoration: BoxDecoration(color: Tx.surface3, borderRadius: BorderRadius.circular(14), border: Border.all(color: Tx.border)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(CupertinoIcons.clock, size: 13, color: Tx.subtle),
                            const SizedBox(width: 5),
                            Text(r, style: Tx.body(13)),
                            const SizedBox(width: 4),
                            GestureDetector(
                              onTap: () async {
                                await MusicRecentSearches.remove(r);
                                await _loadRecent();
                              },
                              child: Icon(CupertinoIcons.xmark, size: 12, color: Tx.subtle),
                            ),
                          ]),
                        ),
                      ),
                  ]),
                ]),
              )
            : const SizedBox(width: double.infinity),
      ),
      const SizedBox(height: 6),
      _chips<String>(musicSources, _source, (v) {
        setState(() => _source = v);
        _emit();
      }, icon: (k) => k == 'audius' ? CupertinoIcons.waveform : null),
      if (widget.showGenres)
        _chips<String?>({null: tr('Todos los géneros'), ...songGenres}, _genre, (v) {
          setState(() => _genre = v);
          _emit();
        }),
    ]);
  }
}
