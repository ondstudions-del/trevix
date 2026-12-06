import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import '../core/nav.dart';
import '../core/paged.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../core/pet_emote_assets.dart';
import '../core/pet_emote_motions.dart';
import '../models/pet_emote.dart';
import 'pet_emote_model_view.dart';
import 'pet_emote_thumb.dart';
import '../models/pet_streak.dart';
import 'common.dart';
import 'emoji_text.dart';

/// Emojis por categoría (los más usados y bien soportados en iOS/Android).
const emojiCategories = <(String, IconData, String)>[
  ('Caras', CupertinoIcons.smiley,
      '😀 😃 😄 😁 😆 😅 🤣 😂 🙂 🙃 😉 😊 😇 🥰 😍 🤩 😘 😗 ☺️ 😚 😙 🥲 😋 😛 😜 🤪 😝 🤑 🤗 🤭 🤫 🤔 🤐 🤨 😐 😑 😶 😏 😒 🙄 😬 🤥 😌 😔 😪 🤤 😴 😷 🤒 🤕 🤢 🤮 🤧 🥵 🥶 🥴 😵 🤯 🤠 🥳 😎 🤓 🧐 😕 😟 🙁 ☹️ 😮 😯 😲 😳 🥺 😦 😧 😨 😰 😥 😢 😭 😱 😖 😣 😞 😓 😩 😫 🥱 😤 😡 😠 🤬 😈 👿 💀 ☠️ 💩 🤡 👹 👺 👻 👽 👾 🤖 😺 😸 😹 😻 😼 😽 🙀 😿 😾'),
  ('Gestos', CupertinoIcons.hand_raised,
      '👋 🤚 🖐️ ✋ 🖖 👌 🤌 🤏 ✌️ 🤞 🤟 🤘 🤙 👈 👉 👆 🖕 👇 ☝️ 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 🦾 🦵 🦶 👂 👃 🧠 👀 👁️ 👅 👄 🙋 🙆 🙅 🤷 🤦 💁 🙇 💃 🕺 👯 🏃 🚶 🧍'),
  ('Corazones', CupertinoIcons.heart,
      '❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 💔 ❣️ 💕 💞 💓 💗 💖 💘 💝 💟 💌 💋 💯 💢 💥 💫 💦 💨 💬 💭 💤 ✨ 🔥 ⭐ 🌟 ⚡ 🌈 ☀️ 🌙'),
  ('Animales', CupertinoIcons.circle_grid_3x3_fill,
      '🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🙈 🙉 🙊 🐔 🐧 🐦 🐤 🦆 🦅 🦉 🦇 🐺 🐗 🐴 🦄 🐝 🦋 🐌 🐞 🐢 🐍 🦖 🐙 🦑 🦀 🐠 🐬 🐳 🦈 🐊 🐘 🦒 🦓 🐪 🐎 🐕 🐈 🐓 🦚 🦜 🌵 🌲 🌳 🌱 🌿 🍀 🍁 🍂 🌷 🌹 🌺 🌸 🌼 🌻 💐'),
  ('Comida', CupertinoIcons.cart,
      '🍏 🍎 🍐 🍊 🍋 🍌 🍉 🍇 🍓 🍈 🍒 🍑 🥭 🍍 🥥 🥝 🍅 🥑 🍆 🥔 🥕 🌽 🌶️ 🥒 🥦 🍄 🥜 🍞 🥐 🥖 🧀 🥚 🍳 🥓 🥩 🍗 🍖 🌭 🍔 🍟 🍕 🥪 🌮 🌯 🥗 🍝 🍜 🍲 🍣 🍱 🍤 🍙 🍚 🍦 🍩 🍪 🎂 🍰 🧁 🍫 🍬 🍭 🍿 ☕ 🍵 🧃 🍺 🍻 🥂 🍷 🍸 🍹 🍾'),
  ('Actividades', CupertinoIcons.sportscourt,
      '⚽ 🏀 🏈 ⚾ 🎾 🏐 🏉 🎱 🏓 🏸 🥊 🥋 ⛳ 🛹 ⛸️ 🎿 🏂 🏋️ 🤸 ⛹️ 🤾 🏌️ 🏄 🏊 🚴 🏆 🥇 🥈 🥉 🏅 🎖️ 🎫 🎟️ 🎪 🎭 🎨 🎬 🎤 🎧 🎼 🎹 🥁 🎷 🎺 🎸 🎻 🎲 🎯 🎳 🎮 🎰 🎉 🎊 🎈 🎁'),
  ('Viajes', CupertinoIcons.airplane,
      '🚗 🚕 🚙 🚌 🏎️ 🚓 🚑 🚒 🚚 🚜 🏍️ 🛵 🚲 🛴 🚨 🚆 🚇 ✈️ 🛫 🛬 🚀 🛸 🚁 ⛵ 🚤 🛳️ ⚓ 🗺️ 🗽 🗼 🏰 🏯 🏟️ 🎡 🎢 🏖️ 🏝️ 🏜️ 🌋 ⛰️ 🏔️ 🏕️ 🏠 🏡 🏢 🏥 🏦 🏨 ⛪ 🕌 🌅 🌄 🌇 🌆 🌃 🌉 🌌 🎆 🎇'),
  ('Objetos', CupertinoIcons.lightbulb,
      '⌚ 📱 💻 ⌨️ 🖥️ 🖨️ 🖱️ 💾 💿 📷 📸 📹 🎥 📞 ☎️ 📺 📻 🎙️ ⏰ ⌛ 💡 🔦 🕯️ 💸 💵 💰 💳 💎 🔧 🔨 🛠️ 🔑 🗝️ 🔒 🔓 🧸 🎀 🛍️ 🎓 👑 💍 👓 🕶️ 👗 👠 👟 🧢 🎒 📚 📖 ✏️ 🖊️ 📝 📌 📎 ✂️ 📅 📈 📉 🧪 💊 🩹'),
  ('Símbolos', CupertinoIcons.number,
      '✅ ☑️ ✔️ ❌ ❎ ➕ ➖ ➗ ✖️ ❓ ❔ ❗ ❕ ‼️ ⁉️ 💲 ♻️ ⚠️ 🚫 ⛔ 🔞 📵 🆗 🆒 🆕 🆓 🆙 🆘 🔝 🔜 ⏩ ⏪ ▶️ ⏸️ ⏹️ 🔀 🔁 🔂 🎵 🎶 ➡️ ⬅️ ⬆️ ⬇️ ↗️ ↘️ 🔄 🔴 🟠 🟡 🟢 🔵 🟣 ⚫ ⚪ 🟤 🔺 🔻 🔷 🔶'),
  ('Banderas', CupertinoIcons.flag,
      '🏳️ 🏴 🏁 🚩 🏳️‍🌈 🇨🇴 🇲🇽 🇦🇷 🇨🇱 🇵🇪 🇪🇨 🇻🇪 🇧🇴 🇺🇾 🇵🇾 🇨🇷 🇵🇦 🇬🇹 🇭🇳 🇸🇻 🇳🇮 🇨🇺 🇩🇴 🇵🇷 🇪🇸 🇺🇸 🇨🇦 🇧🇷 🇬🇧 🇫🇷 🇮🇹 🇩🇪 🇵🇹 🇯🇵 🇰🇷 🇨🇳 🇮🇳'),
];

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

Widget _emojiGlyph(String e, {double size = 28}) => Text(e, style: emojiGlyphStyle(fontSize: size), textAlign: TextAlign.center);

/// Cuadrícula de emojis con pestañas por categoría y «Recientes».
class EmojiGrid extends StatefulWidget {
  const EmojiGrid({super.key, required this.onPick, this.dark = false, this.height = 300});

  final ValueChanged<String> onPick;
  final bool dark;
  final double height;

  @override
  State<EmojiGrid> createState() => _EmojiGridState();
}

class _EmojiGridState extends State<EmojiGrid> {
  int _tab = 0;
  List<String> _recent = RecentEmojis.cached;

  @override
  void initState() {
    super.initState();
    RecentEmojis.load().then((r) {
      if (mounted) setState(() => _recent = r);
    });
  }

  void _pick(String e) {
    RecentEmojis.add(e);
    widget.onPick(e);
  }

  @override
  Widget build(BuildContext context) {
    final hasRecent = _recent.isNotEmpty;
    final tabs = <(String, IconData, List<String>)>[
      if (hasRecent) (tr('Recientes'), CupertinoIcons.clock, _recent),
      for (final c in emojiCategories) (tr(c.$1), c.$2, c.$3.split(' ').where((e) => e.isNotEmpty).toList()),
    ];
    final index = _tab.clamp(0, tabs.length - 1);
    final fg = widget.dark ? Colors.white : Tx.text;
    final muted = widget.dark ? Colors.white54 : Tx.subtle;
    return SizedBox(
      height: widget.height,
      child: Column(children: [
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
            for (var i = 0; i < tabs.length; i++)
              GestureDetector(
                onTap: () => setState(() => _tab = i),
                child: Container(
                  width: 40,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? (widget.dark ? Colors.white24 : Tx.alpha(Tx.accent, .15)) : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(tabs[i].$2, size: 20, color: i == index ? fg : muted),
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 2),
          child: Align(alignment: Alignment.centerLeft, child: Text(tabs[index].$1, style: Tx.body(12, weight: FontWeight.w700, color: muted))),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 46, mainAxisSpacing: 2, crossAxisSpacing: 2),
            itemCount: tabs[index].$3.length,
            itemBuilder: (_, i) {
              final e = tabs[index].$3[i];
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _pick(e),
                child: Center(child: _emojiGlyph(e)),
              );
            },
          ),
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
        EmojiGrid(dark: dark, height: 340, onPick: (e) => Navigator.pop(ctx, e)),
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
}) {
  return showModalBottomSheet<ChatKeyboardPick>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => _ChatKeyboardSheet(pet: pet, allowPet: allowPet, allowStickers: allowStickers),
  );
}

class _ChatKeyboardSheet extends StatefulWidget {
  const _ChatKeyboardSheet({this.pet, required this.allowPet, required this.allowStickers});

  final PetStreak? pet;
  final bool allowPet;
  final bool allowStickers;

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
    final sections = <(String, IconData)>[
      (tr('Emoji'), CupertinoIcons.smiley),
      if (widget.allowStickers) (tr('Stickers'), CupertinoIcons.square_grid_2x2),
      if (widget.allowStickers) (tr('Favoritos'), CupertinoIcons.star_fill),
      if (widget.allowPet) (tr('Mascota'), CupertinoIcons.paw),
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
        Container(width: 38, height: 4, decoration: BoxDecoration(color: Tx.border, borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 8),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            children: [
              for (var i = 0; i < sections.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(sections[i].$2, size: 16, color: i == visibleIndex ? Colors.white : Tx.muted),
                      const SizedBox(width: 6),
                      Text(sections[i].$1, style: Tx.body(13, weight: FontWeight.w700, color: i == visibleIndex ? Colors.white : Tx.text)),
                    ]),
                    selected: i == visibleIndex,
                    onSelected: (_) => _setSection(logical[i]),
                    selectedColor: Tx.purple500,
                    backgroundColor: Tx.surface3,
                    side: BorderSide.none,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
            ],
          ),
        ),
        Expanded(child: _body()),
      ]),
    );
  }

  Widget _body() {
    if (_section == 0) {
      return EmojiGrid(height: 400, onPick: (e) => Navigator.pop(context, ChatKeyboardPick.emoji(e)));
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
                child: Text(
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
          Text(pet.displayName, style: Tx.body(13.5, color: Tx.muted)),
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
          Text(e.name, style: Tx.display(18, weight: FontWeight.w700)),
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
                    child: Text(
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
