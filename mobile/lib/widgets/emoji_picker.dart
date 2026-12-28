import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/emoji_motions.dart';
import '../core/i18n.dart';
import '../core/nav.dart';
import '../core/paged.dart';
import '../core/theme.dart';
import '../core/twemoji.dart';
import '../models/models.dart';
import '../core/pet_emote_assets.dart';
import '../core/pet_emote_motions.dart';
import '../models/pet_emote.dart';
import 'animated_emoji.dart';
import 'pet_emote_model_view.dart';
import 'pet_emote_thumb.dart';
import '../models/pet_streak.dart';
import 'common.dart';
import 'emoji_text.dart';
import 'twemoji_emoji.dart';

/// Emotes de mascota / racha (se envían como texto emoji).
const petEmotes = <(String, String)>[
  ('🔥', 'Racha'),
  ('🥚', 'Huevo'),
  ('🐉', 'Dragón'),
  ('✨', 'Brillo'),
  ('💕', 'Cariño'),
  ('⭐', 'Estrella'),
  ('🐣', 'Pollito'),
  ('🦄', 'Unicornio'),
  ('🐱', 'Gato'),
  ('🐶', 'Perro'),
  ('🦊', 'Zorro'),
  ('🐼', 'Panda'),
  ('🦁', 'León'),
  ('🐻', 'Oso'),
  ('🐸', 'Rana'),
  ('💫', 'Magia'),
];

/// Emojis rápidos para comentar y reaccionar.
const quickEmojis = ['❤️', '😂', '😍', '🔥', '👏', '😮', '😢', '🙌'];

/// Resultado del teclado del chat: emoji, sticker/GIF o acción de mascota.
class ChatKeyboardPick {
  const ChatKeyboardPick.emoji(this.emoji)
      : gif = null,
        petInvite = false,
        petEmoteKey = null,
        petEmoteMotion = null;
  const ChatKeyboardPick.gif(this.gif)
      : emoji = null,
        petInvite = false,
        petEmoteKey = null,
        petEmoteMotion = null;
  const ChatKeyboardPick.petInvite()
      : emoji = null,
        gif = null,
        petInvite = true,
        petEmoteKey = null,
        petEmoteMotion = null;
  const ChatKeyboardPick.petEmote(this.petEmoteKey, {this.petEmoteMotion})
      : emoji = null,
        gif = null,
        petInvite = false;

  final String? emoji;
  final Gif? gif;
  final bool petInvite;
  final String? petEmoteKey;
  final String? petEmoteMotion;

  bool get isPetEmote => petEmoteKey != null && petEmoteKey!.isNotEmpty;
}

/// Recientes del teléfono (los últimos 24 elegidos).
class RecentEmojis {
  static const _key = 'recent_emojis';
  static List<String> _cache = const [];

  static Future<List<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    _cache = prefs.getStringList(_key) ?? const [];
    return _cache;
  }

  static List<String> get cached => _cache;

  static Future<void> add(String emoji) async {
    final next = [emoji, ..._cache.where((e) => e != emoji)].take(24).toList();
    _cache = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, next);
  }
}

/// Tono de piel elegido en el teclado (se guarda en el teléfono).
class EmojiSkinTone {
  static const _key = 'emoji_skin_tone';
  static int value = 0;

  static Future<int> load() async {
    value = (await SharedPreferences.getInstance()).getInt(_key) ?? 0;
    return value;
  }

  static Future<void> set(int tone) async {
    value = tone;
    await (await SharedPreferences.getInstance()).setInt(_key, tone);
  }
}

IconData _categoryIcon(String id) => switch (id) {
      'recent' => CupertinoIcons.clock,
      'smileys' => CupertinoIcons.smiley,
      'people' => CupertinoIcons.person_2,
      'animals' => CupertinoIcons.paw,
      'food' => Icons.local_cafe_outlined,
      'travel' => CupertinoIcons.car_detailed,
      'activities' => CupertinoIcons.sportscourt,
      'objects' => CupertinoIcons.lightbulb,
      'symbols' => CupertinoIcons.heart,
      'flags' => CupertinoIcons.flag,
      _ => CupertinoIcons.circle_grid_3x3,
    };

/// Teclado de emojis TREVIX estilo iOS: un solo desplazamiento con secciones, barra de categorías y tono de piel.
class EmojiGrid extends StatefulWidget {
  const EmojiGrid({super.key, required this.onPick, this.dark = false, this.height = 300});

  final ValueChanged<String> onPick;
  final bool dark;
  final double height;

  @override
  State<EmojiGrid> createState() => _EmojiGridState();
}

class _EmojiGridState extends State<EmojiGrid> {
  static const _cols = 8;
  static const _headerH = 30.0;
  static const _sectionGap = 6.0;
  static const _hPad = 6.0;

  List<String> _recent = RecentEmojis.cached;
  int _tone = EmojiSkinTone.value;
  bool _tonesOpen = false;
  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';
  int _active = 0;
  bool _jumping = false;
  List<double> _offsets = const [];

  @override
  void initState() {
    super.initState();
    unawaited(TwemojiCatalog.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    }));
    RecentEmojis.load().then((r) {
      if (mounted) setState(() => _recent = r.where(TwemojiCatalog.isAllowed).toList());
    });
    EmojiSkinTone.load().then((t) {
      if (mounted && t != _tone) setState(() => _tone = t);
    });
    TwemojiCatalog.ready.addListener(_onReady);
    _scroll.addListener(_onScroll);
  }

  void _onReady() {
    if (!mounted) return;
    setState(() => _recent = _recent.where(TwemojiCatalog.isAllowed).toList());
  }

  @override
  void dispose() {
    TwemojiCatalog.ready.removeListener(_onReady);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_jumping || _offsets.isEmpty) return;
    final y = _scroll.offset + 8;
    var i = 0;
    while (i + 1 < _offsets.length && _offsets[i + 1] <= y) {
      i++;
    }
    if (i != _active) setState(() => _active = i);
  }

  void _pick(String e) {
    if (!TwemojiCatalog.isAllowed(e)) return;
    unawaited(RecentEmojis.add(e));
    widget.onPick(e);
  }

  Future<void> _longPick(String e, EmojiMotion _) async {
    final motion = await showEmojiMotionPicker(context, e);
    if (!mounted || motion == null) return;
    _pick(e);
  }

  Future<void> _jumpTo(int i) async {
    if (i >= _offsets.length || !_scroll.hasClients) return;
    setState(() => _active = i);
    _jumping = true;
    final target = _offsets[i].clamp(0.0, _scroll.position.maxScrollExtent);
    await _scroll.animateTo(target, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    _jumping = false;
  }

  void _setTone(int t) {
    setState(() {
      _tone = t;
      _tonesOpen = false;
    });
    unawaited(EmojiSkinTone.set(t));
  }

  List<String> _hits = const [];
  bool _searching = false;
  int _searchSeq = 0;

  Future<void> _runSearch(String value) async {
    final q = value.trim();
    final seq = ++_searchSeq;
    setState(() {
      _query = q;
      _searching = q.isNotEmpty;
    });
    if (q.isEmpty) return;
    final found = await TwemojiCatalog.search(q);
    if (!mounted || seq != _searchSeq) return;
    final direct = TwemojiCatalog.isAllowed(q) && q.runes.any((r) => r > 0x2000) ? [q] : const <String>[];
    final seen = <String>{};
    setState(() {
      _hits = [for (final e in [...direct, ...found]) if (seen.add(e)) e];
      _searching = false;
    });
  }

  Widget _cell(String e) => RepaintBoundary(
        child: EmojiKeyCell(emoji: TwemojiCatalog.withTone(e, _tone), size: 30, onPick: _pick, onLongPick: _longPick),
      );

  Widget _grid(List<String> items) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(_hPad, 0, _hPad, _sectionGap),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: _cols),
          delegate: SliverChildBuilderDelegate((_, i) => _cell(items[i]), childCount: items.length, addAutomaticKeepAlives: false),
        ),
      );

  Widget _header(String text, Color color) => SliverToBoxAdapter(
        child: SizedBox(
          height: _headerH,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Text(text.toUpperCase(), style: Tx.body(11.5, weight: FontWeight.w700, color: color).copyWith(letterSpacing: .5)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final muted = dark ? Colors.white54 : Tx.subtle;
    final text = dark ? Colors.white : Tx.text;
    final fill = dark ? Colors.white10 : Tx.surface3;
    if (!TwemojiCatalog.loaded) {
      return SizedBox(height: widget.height, child: const Center(child: Loading()));
    }
    final cats = TwemojiCatalog.keyboardCategories;
    final sections = <(String, String, List<String>)>[
      if (_recent.isNotEmpty) ('recent', tr('Usados con frecuencia'), _recent),
      for (final c in cats) (c.id, tr(c.label), c.emojis),
    ];
    final active = _active.clamp(0, sections.length - 1);

    return SizedBox(
      height: widget.height,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
          child: Row(children: [
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 38,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(Tx.radiusMd),
                  border: Border.all(color: _query.isNotEmpty ? Tx.alpha(Tx.purple500, .6) : Colors.transparent),
                ),
                child: TextField(
                  controller: _search,
                  style: Tx.body(14.5, color: text),
                  cursorColor: Tx.accent,
                  textAlignVertical: TextAlignVertical.center,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: tr('Buscar: feliz, amor, fiesta…'),
                    hintStyle: Tx.body(14, color: muted),
                    prefixIcon: Icon(CupertinoIcons.search, size: 17, color: _query.isNotEmpty ? Tx.accent : muted),
                    suffixIcon: _query.isNotEmpty
                        ? GestureDetector(
                            onTap: () {
                              _search.clear();
                              _runSearch('');
                            },
                            child: Icon(CupertinoIcons.xmark_circle_fill, size: 16, color: muted),
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                  ),
                  onChanged: _runSearch,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: tr('Tono de piel'),
              child: GestureDetector(
                onTap: () => setState(() => _tonesOpen = !_tonesOpen),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: fill,
                    shape: BoxShape.circle,
                    border: Border.all(color: _tonesOpen ? Tx.accent : Colors.transparent, width: 1.5),
                  ),
                  child: TwemojiEmoji(TwemojiCatalog.toneSwatches[_tone], size: 20),
                ),
              ),
            ),
          ]),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: !_tonesOpen
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(14)),
                    child: Row(children: [
                      for (var t = 0; t < TwemojiCatalog.toneSwatches.length; t++)
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _setTone(t),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: t == _tone ? (dark ? Colors.white24 : Tx.surface1) : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: t == _tone && !dark ? [BoxShadow(color: Colors.black.withAlpha(18), blurRadius: 6, offset: const Offset(0, 2))] : null,
                              ),
                              child: AnimatedScale(
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOutBack,
                                scale: t == _tone ? 1.15 : 1,
                                child: TwemojiEmoji(TwemojiCatalog.toneSwatches[t], size: 24),
                              ),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
        ),
        Expanded(
          child: _query.isNotEmpty
              ? Builder(builder: (_) {
                  if (_searching && _hits.isEmpty) return const Center(child: CupertinoActivityIndicator());
                  if (_hits.isEmpty) {
                    return Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const TwemojiEmoji('🔍', size: 34),
                        const SizedBox(height: 10),
                        Text(tr('No encontramos emojis para «{q}»', {'q': _query}), style: Tx.body(14, weight: FontWeight.w600, color: text)),
                        const SizedBox(height: 4),
                        Text(tr('Prueba con otra palabra, como «risa» o «corazón».'), style: Tx.body(12.5, color: muted)),
                      ]),
                    );
                  }
                  return CustomScrollView(slivers: [
                    _header(tr('{n} resultados', {'n': '${_hits.length}'}), muted),
                    _grid(_hits),
                  ]);
                })
              : LayoutBuilder(builder: (context, box) {
                  final cell = (box.maxWidth - _hPad * 2) / _cols;
                  var y = 0.0;
                  final offsets = <double>[];
                  for (final s in sections) {
                    offsets.add(y);
                    y += _headerH + (s.$3.length / _cols).ceil() * cell + _sectionGap;
                  }
                  _offsets = offsets;
                  return CustomScrollView(
                    controller: _scroll,
                    cacheExtent: 400,
                    slivers: [
                      for (final s in sections) ...[_header(s.$2, muted), _grid(s.$3)],
                      const SliverToBoxAdapter(child: SizedBox(height: 8)),
                    ],
                  );
                }),
        ),
        if (_query.isEmpty)
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Colors.white12 : Tx.border, width: .6))),
            child: Row(children: [
              for (var i = 0; i < sections.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _jumpTo(i),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      AnimatedScale(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutBack,
                        scale: i == active ? 1.12 : 1,
                        child: Icon(_categoryIcon(sections[i].$1), size: 19, color: i == active ? text : muted),
                      ),
                      const SizedBox(height: 4),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        width: i == active ? 16 : 0,
                        height: 3,
                        decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(2)),
                      ),
                    ]),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }
}

/// Hoja solo de emojis (comentarios, etc.).
Future<String?> pickEmoji(BuildContext context, {bool dark = false}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => Container(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).padding.bottom),
      decoration: BoxDecoration(
        color: dark ? const Color(0xF2141418) : Tx.surface1,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 8),
        Container(width: 38, height: 4, decoration: BoxDecoration(color: dark ? Colors.white30 : Tx.border, borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 6),
        EmojiGrid(dark: dark, height: 400, onPick: (e) => Navigator.pop(ctx, e)),
      ]),
    ),
  );
}

/// Teclado del chat: Emoji · Stickers · Favoritos · Mascota.
Future<ChatKeyboardPick?> pickChatKeyboard(
  BuildContext context, {
  PetStreak? pet,
  bool allowPet = true,
  bool allowStickers = true,
  ValueChanged<String>? onEmoji,
  TextEditingController? input,
  VoidCallback? onSend,
}) {
  return showModalBottomSheet<ChatKeyboardPick>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: onEmoji != null ? Colors.transparent : null,
    isScrollControlled: true,
    builder: (ctx) => _ChatKeyboardSheet(
      pet: pet,
      allowPet: allowPet,
      allowStickers: allowStickers,
      onEmoji: onEmoji,
      input: input,
      onSend: onSend,
    ),
  );
}

class _ChatKeyboardSheet extends StatefulWidget {
  const _ChatKeyboardSheet({this.pet, required this.allowPet, required this.allowStickers, this.onEmoji, this.input, this.onSend});

  final PetStreak? pet;
  final bool allowPet;
  final bool allowStickers;

  /// Con él, tocar un emoji lo inserta y el teclado sigue abierto (como en WhatsApp).
  final ValueChanged<String>? onEmoji;

  /// Campo del chat: se muestra encima de los emojis para ver lo escrito y borrar.
  final TextEditingController? input;
  final VoidCallback? onSend;

  @override
  State<_ChatKeyboardSheet> createState() => _ChatKeyboardSheetState();
}

class _ChatKeyboardSheetState extends State<_ChatKeyboardSheet> {
  late int _section; // 0 emoji, 1 stickers, 2 favorites, 3 pet
  final _search = TextEditingController();
  Timer? _debounce;
  late Paged<Gif> _list;
  final Set<String> _favorites = {};
  PetEmoteCatalog? _petCatalog;
  bool _petCatalogLoading = false;

  @override
  void initState() {
    super.initState();
    _section = 0;
    _list = Paged<Gif>('gifs/sticker', Gif.fromJson);
    if (widget.allowStickers) {
      _loadFavorites();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _list.dispose();
    super.dispose();
  }

  Future<void> _loadFavorites() async {
    try {
      final res = await api.get('me/stickers/favorites');
      if (!mounted) return;
      setState(() => _favorites
        ..clear()
        ..addAll(res.list.map((j) => asStr(j['id'])).where((id) => id.isNotEmpty)));
    } catch (_) {}
  }

  void _setSection(int i) {
    if (i == _section) return;
    setState(() => _section = i);
    if (i == 1 || i == 2) _reloadGifs();
    if (i == 3 && _petCatalog == null && !_petCatalogLoading) unawaited(_loadPetCatalog());
  }

  Future<void> _loadPetCatalog() async {
    setState(() => _petCatalogLoading = true);
    try {
      final cat = await PetEmoteAssets.fetchCatalog();
      if (mounted) {
        setState(() => _petCatalog = cat);
        // Solo emotes desbloqueados/gratis primero; el resto bajo demanda al tocar.
        prefetchPetEmoteModels(cat.emotes.where((e) => e.canSend).take(4));
        unawaited(PetEmoteAssets.warmAll());
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _petCatalogLoading = false);
    }
  }

  void _reloadGifs() {
    final old = _list;
    final onFav = _section == 2;
    final next = onFav
        ? Paged<Gif>('me/stickers/favorites', Gif.fromJson)
        : Paged<Gif>('gifs/sticker', Gif.fromJson, query: {if (_search.text.trim().isNotEmpty) 'q': _search.text.trim()});
    setState(() => _list = next);
    next.refresh();
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  Future<void> _toggleFavorite(Gif gif) async {
    if (gif.id.isEmpty) return;
    final saved = _favorites.contains(gif.id);
    setState(() => saved ? _favorites.remove(gif.id) : _favorites.add(gif.id));
    try {
      if (saved) {
        await api.delete('me/stickers/favorites/${Uri.encodeComponent(gif.id)}');
        if (_section == 2 && mounted) setState(() => _list.items.removeWhere((g) => g.id == gif.id));
      } else {
        await api.post('me/stickers/favorites', {'id': gif.id, 'kind': gif.kind});
      }
      if (mounted) toast(context, saved ? tr('Quitado de favoritos.') : tr('Guardado en favoritos.'));
    } catch (e) {
      if (!mounted) return;
      setState(() => saved ? _favorites.add(gif.id) : _favorites.remove(gif.id));
      toastError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final height = (mq.size.height * .55).clamp(360.0, 520.0);
    final sections = <(String, IconData, IconData)>[
      (tr('Emoji'), CupertinoIcons.smiley, CupertinoIcons.smiley_fill),
      if (widget.allowStickers) (tr('Stickers'), CupertinoIcons.square_grid_2x2, CupertinoIcons.square_grid_2x2_fill),
      if (widget.allowStickers) (tr('Favoritos'), CupertinoIcons.star, CupertinoIcons.star_fill),
      if (widget.allowPet) (tr('Mascota'), CupertinoIcons.paw, CupertinoIcons.paw_solid),
    ];
    // Map visible index → logical section id
    final logical = <int>[
      0,
      if (widget.allowStickers) 1,
      if (widget.allowStickers) 2,
      if (widget.allowPet) 3,
    ];
    final visibleIndex = logical.indexOf(_section).clamp(0, sections.length - 1);

    return Container(
      height: height + mq.padding.bottom,
      padding: EdgeInsets.only(bottom: mq.padding.bottom),
      decoration: BoxDecoration(
        color: Tx.surface1,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(children: [
        const SizedBox(height: 8),
        Container(width: 36, height: 4, decoration: BoxDecoration(color: Tx.borderStrong, borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Container(
            height: 42,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Tx.surface2,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Tx.border),
            ),
            child: LayoutBuilder(builder: (context, box) {
              final w = box.maxWidth / sections.length;
              return Stack(children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutBack,
                  left: w * visibleIndex,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: Tx.brand,
                      borderRadius: BorderRadius.circular(13),
                      boxShadow: [BoxShadow(color: Tx.alpha(Tx.purple, .32), blurRadius: 14, offset: const Offset(0, 4))],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Row(children: [
                  for (var i = 0; i < sections.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (logical[i] != _section) HapticFeedback.selectionClick();
                          _setSection(logical[i]);
                        },
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: i == visibleIndex ? 1 : 0),
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          builder: (context, t, _) {
                            final color = Color.lerp(Tx.muted, Colors.white, t)!;
                            return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Transform.scale(
                                scale: 1 + .12 * t,
                                child: Icon(t > .5 ? sections[i].$3 : sections[i].$2, size: 15, color: color),
                              ),
                              if (sections.length < 4 || i == visibleIndex || box.maxWidth > 360) ...[
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    sections[i].$1,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Tx.body(12.5, weight: t > .5 ? FontWeight.w700 : FontWeight.w500, color: color),
                                  ),
                                ),
                              ],
                            ]);
                          },
                        ),
                      ),
                    ),
                  ]),
                ),
              ]);
            }),
          ),
        ),
        if (_section == 0 && widget.input != null) _inputPreview(widget.input!),
        const SizedBox(height: 6),
        Expanded(child: _body()),
      ]),
    );
  }

  /// Lo que se va escribiendo con los emojis, con borrar y enviar (el campo del chat queda detrás del teclado).
  Widget _inputPreview(TextEditingController input) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: input,
        builder: (context, v, _) {
          final empty = v.text.isEmpty;
          return Row(children: [
            Expanded(
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: Tx.surface3,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Tx.border),
                ),
                child: empty
                    ? Text(
                        tr('Mensaje'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.ltr,
                        style: Tx.body(15, color: Tx.subtle),
                      )
                    : Directionality(
                        textDirection: TextDirection.ltr,
                        child: EmojiText(
                          v.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Tx.body(15, color: Tx.text),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: empty ? null : () => _backspace(input),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: Tx.surface3, shape: BoxShape.circle, border: Border.all(color: Tx.border)),
                child: Icon(CupertinoIcons.delete_left, size: 19, color: empty ? Tx.subtle : Tx.text),
              ),
            ),
            if (widget.onSend != null) ...[
              const SizedBox(width: 6),
              GestureDetector(
                onTap: empty
                    ? null
                    : () {
                        Navigator.pop(context);
                        widget.onSend!();
                      },
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(gradient: empty ? null : Tx.brand, color: empty ? Tx.surface3 : null, shape: BoxShape.circle),
                  child: Icon(CupertinoIcons.arrow_up, size: 20, color: empty ? Tx.subtle : Colors.white),
                ),
              ),
            ],
          ]);
        },
      ),
    );
  }

  /// Borra el último carácter completo (un emoji con tono de piel o bandera cuenta como uno).
  void _backspace(TextEditingController input) {
    final text = input.text;
    if (text.isEmpty) return;
    final sel = input.selection;
    final end = sel.isValid ? sel.end : text.length;
    if (sel.isValid && sel.start != sel.end) {
      input.value = TextEditingValue(text: text.replaceRange(sel.start, sel.end, ''), selection: TextSelection.collapsed(offset: sel.start));
      return;
    }
    if (end <= 0) return;
    final chars = text.substring(0, end).characters;
    final kept = chars.skipLast(1).toString();
    input.value = TextEditingValue(text: kept + text.substring(end), selection: TextSelection.collapsed(offset: kept.length));
    HapticFeedback.selectionClick();
  }

  Widget _body() {
    if (_section == 0) {
      final onEmoji = widget.onEmoji;
      return EmojiGrid(
        height: 440,
        onPick: (e) {
          if (onEmoji != null) {
            HapticFeedback.selectionClick();
            onEmoji(e);
          } else {
            Navigator.pop(context, ChatKeyboardPick.emoji(e));
          }
        },
      );
    }
    if (_section == 3) return _petBody();
    return _stickersBody();
  }

  Widget _stickersBody() {
    final onFav = _section == 2;
    return Column(children: [
      if (!onFav)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), () {
                if (mounted) setState(_reloadGifs);
              });
            },
            style: Tx.body(15),
            decoration: fieldDecoration(tr('Buscar stickers'), prefix: Icon(CupertinoIcons.search, color: Tx.subtle, size: 20)),
          ),
        )
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: Text(tr('Mantén presionado para quitar de favoritos.'), style: Tx.body(12.5, color: Tx.muted)),
        ),
      Expanded(
        child: ListenableBuilder(
          listenable: _list,
          builder: (context, _) {
            if (_list.items.isEmpty) {
              if (_list.error != null) return ErrorState(error: _list.error!, onRetry: _list.retry);
              if (_list.loading || !_list.loaded) {
                if (!_list.loading && !_list.loaded) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && (_section == 1 || _section == 2)) _list.refresh();
                  });
                }
                return const Loading();
              }
              return EmptyState(
                icon: onFav ? CupertinoIcons.star : CupertinoIcons.square_grid_2x2,
                title: onFav ? tr('Sin favoritos') : tr('Sin resultados'),
                message: onFav ? tr('Mantén presionado un sticker para guardarlo aquí.') : tr('Prueba con otra palabra.'),
              );
            }
            return NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.extentAfter < 400) _list.loadMore();
                return false;
              },
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 8, crossAxisSpacing: 8),
                itemCount: _list.items.length,
                itemBuilder: (_, i) {
                  final gif = _list.items[i];
                  return GestureDetector(
                    onTap: () => Navigator.pop(context, ChatKeyboardPick.gif(gif)),
                    onLongPress: () => _toggleFavorite(gif),
                    child: Stack(fit: StackFit.expand, children: [
                      Container(
                        decoration: BoxDecoration(color: Tx.surface3, borderRadius: BorderRadius.circular(12)),
                        clipBehavior: Clip.antiAlias,
                        child: NetImage(gif.url, fit: BoxFit.contain),
                      ),
                      if (_favorites.contains(gif.id))
                        const Positioned(
                          top: 4,
                          right: 4,
                          child: Icon(CupertinoIcons.star_fill, size: 14, color: Color(0xFFFFC53D)),
                        ),
                    ]),
                  );
                },
              ),
            );
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text('Powered by GIPHY', style: Tx.body(11, weight: FontWeight.w600, color: Tx.subtle)),
      ),
    ]);
  }

  Future<void> _pickPetEmote(PetEmoteItem e) async {
    if (!e.canSend && !e.free) {
      Navigator.pop(context, ChatKeyboardPick.petEmote(e.key));
      return;
    }
    final motion = await showPetEmoteMotionPicker(context, e);
    if (!mounted || motion == null) return;
    Navigator.pop(context, ChatKeyboardPick.petEmote(e.key, petEmoteMotion: motion.id));
  }

  Widget _petEmoteTile(PetEmoteItem e) {
    final locked = !e.canSend;
    final price = e.price?.formatted ?? Money.local(50).formatted;
    return GestureDetector(
      onTap: () => unawaited(_pickPetEmote(e)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Tx.radiusMd),
          border: Border.all(color: Tx.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PetEmotePoster(emoteKey: e.key, pack: e.pack, seasonal: e.seasonal),
            // Velo inferior para que el nombre se lea sobre cualquier escena.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 18, 6, 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Tx.alpha(const Color(0xFF000000), .72)],
                  ),
                ),
                child: TxEmojiText(
                  e.name,
                  style: Tx.body(10.5, weight: FontWeight.w700, color: Colors.white, height: 1.15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            if (e.free && !locked)
              Positioned(left: 5, top: 5, child: PetEmoteBadge(label: tr('Gratis'), color: Tx.success)),
            if (e.seasonal)
              Positioned(
                right: 5,
                top: 5,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Tx.alpha(const Color(0xFF000000), .45),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(petEmoteSeasonIcon, size: 13, color: Colors.white),
                ),
              ),
            if (locked)
              Container(
                color: Tx.alpha(const Color(0xFF000000), .5),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(CupertinoIcons.lock_fill, color: Colors.white, size: 20),
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(gradient: Tx.brand, borderRadius: BorderRadius.circular(99)),
                      child: Text(price, style: Tx.body(11, weight: FontWeight.w800, color: Colors.white)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _petEmoteSection(String title, List<PetEmoteItem> items, {IconData? icon}) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 10, top: 2),
        child: Row(children: [
          if (icon != null) ...[
            ShaderMask(
              shaderCallback: (r) => Tx.brand.createShader(r),
              child: Icon(icon, size: 16, color: Colors.white),
            ),
            const SizedBox(width: 6),
          ],
          Text(title, style: Tx.display(15, weight: FontWeight.w700)),
          const SizedBox(width: 8),
          Text('${items.length}', style: Tx.body(12, weight: FontWeight.w600, color: Tx.subtle)),
        ]),
      ),
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1,
        ),
        itemCount: items.length,
        itemBuilder: (_, i) => _petEmoteTile(items[i]),
      ),
      const SizedBox(height: 18),
    ]);
  }

  Widget _petBody() {
    final pet = widget.pet;
    final active = pet != null && pet.isActive;
    final invite = pet != null && pet.isInvite;
    final catalog = _petCatalog;
    final december = DateTime.now().month == 12;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        if (active) ...[
          Row(children: [
            Icon(CupertinoIcons.flame_fill, color: Tx.warning, size: 22),
            const SizedBox(width: 8),
            Text(
              pet.hatched
                  ? tr('Racha: {n} días', {'n': '${pet.streakDays}'})
                  : tr('Huevo incubando'),
              style: Tx.display(16, weight: FontWeight.w700),
            ),
          ]),
          const SizedBox(height: 4),
          TxEmojiText(pet.displayName, style: Tx.body(13.5, color: Tx.muted)),
          const SizedBox(height: 14),
          if (_petCatalogLoading && catalog == null)
            const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Loading())
          else if (catalog != null) ...[
            if (december) ...[
              _petEmoteSection(tr('Navidad'), catalog.emotes.where((e) => e.seasonal).toList(), icon: CupertinoIcons.snow),
            ],
            _petEmoteSection(
              tr('Emotes 3D'),
              catalog.emotes.where((e) => december ? !e.seasonal : true).toList(),
              icon: CupertinoIcons.cube_fill,
            ),
            if (catalog.staffUnlimited)
              Text(tr('Cuenta staff: todos los emotes desbloqueados.'), style: Tx.body(11.5, color: Tx.muted)),
          ] else
            ErrorState(error: tr('No se pudo cargar el catálogo.'), onRetry: _loadPetCatalog),
        ] else if (invite) ...[
          Text(tr('Invitación pendiente'), style: Tx.display(16, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            pet.myAccepted
                ? tr('Esperando a que la otra persona acepte…')
                : tr('Hay una invitación para criar una mascota en este chat. Acéptala en la tarjeta de arriba.'),
            style: Tx.body(13.5, color: Tx.muted, height: 1.35),
          ),
        ] else ...[
          Text(tr('Criar una mascota'), style: Tx.display(16, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            tr('Invita a esta persona a criar una mascota juntos: huevo 3D, racha diaria y emotes especiales.'),
            style: Tx.body(13.5, color: Tx.muted, height: 1.35),
          ),
          const SizedBox(height: 16),
          GradientButton(
            label: tr('Invitar a criar mascota'),
            onPressed: () => Navigator.pop(context, const ChatKeyboardPick.petInvite()),
            height: 46,
          ),
        ],
      ],
    );
  }
}

Future<PetEmoteMotion?> showPetEmoteMotionPicker(BuildContext context, PetEmoteItem e) {
  return showModalBottomSheet<PetEmoteMotion>(
    context: context,
    backgroundColor: Tx.surface1,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Tx.radiusLg))),
    builder: (ctx) => _PetEmoteMotionSheet(emote: e),
  );
}

class _PetEmoteMotionSheet extends StatefulWidget {
  const _PetEmoteMotionSheet({required this.emote});

  final PetEmoteItem emote;

  @override
  State<_PetEmoteMotionSheet> createState() => _PetEmoteMotionSheetState();
}

class _PetEmoteMotionSheetState extends State<_PetEmoteMotionSheet> {
  late PetEmoteMotion _selected;

  @override
  void initState() {
    super.initState();
    _selected = PetEmoteMotions.defaultForPack(widget.emote.pack);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.emote;
    final motions = PetEmoteMotions.forPack(e.pack);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: Tx.borderStrong, borderRadius: BorderRadius.circular(99)),
          ),
          const SizedBox(height: 14),
          TxEmojiText(e.name, style: Tx.display(18, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(tr('Elige un movimiento'), style: Tx.body(13.5, color: Tx.muted)),
          const SizedBox(height: 14),
          Container(
            height: 230,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Tx.radiusLg),
              border: Border.all(color: Tx.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: PetEmoteModelView(
              emoteKey: e.key,
              pack: e.pack,
              seasonal: e.seasonal,
              height: 230,
              motionId: _selected.id,
              borderRadius: BorderRadius.zero,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final m in motions)
                InkWell(
                  onTap: () => setState(() => _selected = m),
                  borderRadius: BorderRadius.circular(20),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: _selected.id == m.id ? Tx.brand : null,
                      color: _selected.id == m.id ? null : Tx.surface3,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _selected.id == m.id ? Colors.transparent : Tx.border),
                    ),
                    child: TxEmojiText(
                      '${m.emoji} ${m.label}',
                      style: Tx.body(
                        13,
                        weight: FontWeight.w700,
                        color: _selected.id == m.id ? Colors.white : Tx.text,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          GradientButton(
            label: tr('Enviar {motion}', {'motion': _selected.label}),
            onPressed: () => Navigator.pop(context, _selected),
            height: 48,
          ),
        ],
      ),
    );
  }
}
