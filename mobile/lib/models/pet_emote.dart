import 'models.dart';

class PetEmoteItem {
  PetEmoteItem({
    required this.key,
    required this.name,
    required this.pack,
    required this.seasonal,
    this.seasonMonth,
    required this.priceCents,
    required this.free,
    required this.owned,
    required this.canSend,
    this.glbUrl,
    this.thumbUrl,
    required this.sortOrder,
  });

  factory PetEmoteItem.fromJson(Json j) => PetEmoteItem(
        key: asStr(j['key']),
        name: asStr(j['name']),
        pack: asStr(j['pack']),
        seasonal: asBool(j['seasonal']),
        seasonMonth: asIntOrNull(j['season_month']),
        priceCents: asInt(j['price_cents']),
        free: asBool(j['free']),
        owned: asBool(j['owned']),
        canSend: asBool(j['can_send']),
        glbUrl: asStrOrNull(j['glb_url']),
        thumbUrl: asStrOrNull(j['thumb_url']),
        sortOrder: asInt(j['sort_order']),
      );

  final String key;
  final String name;
  final String pack;
  final bool seasonal;
  final int? seasonMonth;
  final int priceCents;
  final bool free;
  final bool owned;
  final bool canSend;
  final String? glbUrl;
  final String? thumbUrl;
  final int sortOrder;

  bool get locked => !canSend && !free;
  Money? get price => priceCents > 0 ? Money.local(priceCents) : null;
}

class PetEmoteCatalog {
  PetEmoteCatalog({required this.version, required this.staffUnlimited, required this.priceCents, required this.emotes});

  factory PetEmoteCatalog.fromJson(Json j) => PetEmoteCatalog(
        version: asInt(j['version']),
        staffUnlimited: asBool(j['staff_unlimited']),
        priceCents: asInt(j['price_cents'], 50),
        emotes: asList(j['emotes'], PetEmoteItem.fromJson),
      );

  final int version;
  final bool staffUnlimited;
  final int priceCents;
  final List<PetEmoteItem> emotes;
}