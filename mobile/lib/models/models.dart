// Modelos de la API v1 (formas definidas en app/Api/Present.php). El análisis es tolerante: un campo que falta
// toma un valor vacío en lugar de romper la pantalla.

import 'dart:math' as math;

import '../core/chat_presence.dart';
import '../core/e2ee.dart' show E2eePayload;
import '../core/i18n.dart';

typedef Json = Map<String, dynamic>;

int asInt(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? fallback;
  return fallback;
}

int? asIntOrNull(dynamic v) => v == null ? null : asInt(v);

double asDouble(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

bool asBool(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

String asStr(dynamic v, [String fallback = '']) => v == null ? fallback : '$v';

String? asStrOrNull(dynamic v) {
  if (v == null) return null;
  final s = '$v';
  return s.isEmpty ? null : s;
}

DateTime? asDate(dynamic v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

Json asMap(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

Json? asMapOrNull(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : null;

List<T> asList<T>(dynamic v, T Function(Json) parse) => v is List ? v.whereType<Map>().map((e) => parse(Map<String, dynamic>.from(e))).toList() : <T>[];

class Relation {
  Relation({this.following = false, this.requested = false, this.followsYou = false});

  factory Relation.fromJson(Json j) => Relation(following: asBool(j['following']), requested: asBool(j['requested']), followsYou: asBool(j['follows_you']));

  bool following;
  bool requested;
  bool followsYou;
}

class User {
  User({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.isVerified = false,
    this.isPrivate = false,
    this.bio = '',
    this.followersCount = 0,
    this.relation,
    this.reason,
    this.mutualsCount = 0,
    this.mutualAvatars = const [],
    this.website,
    this.country,
    this.coverUrl,
    this.accountType = 'personal',
    this.creatorCategory,
    this.creatorLabel,
    this.isMusicArtist = false,
    this.isDeveloper = false,
    this.isStreamer = false,
    this.role = 'user',
    this.online = false,
    this.followingCount = 0,
    this.postsCount = 0,
    this.createdAt,
    this.extraDate,
    this.isAdult = false,
    this.adultLabel,
  });

  factory User.fromJson(Json j) => User(
        id: asInt(j['id']),
        username: asStr(j['username']),
        displayName: asStr(j['display_name'], asStr(j['username'])),
        avatarUrl: asStrOrNull(j['avatar_url']),
        isVerified: asBool(j['is_verified']),
        isPrivate: asBool(j['is_private']),
        bio: asStr(j['bio']),
        followersCount: asInt(j['followers_count']),
        relation: j['relation'] is Map ? Relation.fromJson(asMap(j['relation'])) : null,
        reason: asStrOrNull(j['reason']),
        mutualsCount: asInt(j['mutuals_count']),
        mutualAvatars: j['mutual_avatars'] is List
            ? [for (final e in j['mutual_avatars'] as List) if (asStr(e).isNotEmpty) asStr(e)]
            : const [],
        website: asStrOrNull(j['website']),
        country: asStrOrNull(j['country']),
        coverUrl: asStrOrNull(j['cover_url']),
        accountType: asStr(j['account_type'], 'personal'),
        creatorCategory: asStrOrNull(j['creator_category']),
        creatorLabel: asStrOrNull(j['creator_label']),
        isMusicArtist: asBool(j['is_music_artist']),
        isDeveloper: asBool(j['is_developer']),
        isStreamer: asBool(j['is_streamer']) || asStr(j['creator_category']) == 'stream',
        role: asStr(j['role'], 'user'),
        online: asBool(j['online']),
        followingCount: asInt(j['following_count']),
        postsCount: asInt(j['posts_count']),
        createdAt: asDate(j['created_at']),
        extraDate: asDate(j['viewed_at'] ?? j['requested_at'] ?? j['blocked_at']),
        isAdult: asBool(j['is_adult']),
        adultLabel: () {
          final l = asStr(j['adult_label']);
          return l == 'explicit' || l == 'adult' ? l : (asBool(j['is_adult']) ? 'adult' : null);
        }(),
      );

  final int id;
  String username;
  String displayName;
  String? avatarUrl;
  bool isVerified;
  bool isPrivate;
  String bio;
  int followersCount;
  Relation? relation;
  final String? reason;
  final int mutualsCount;
  final List<String> mutualAvatars;
  String? website;
  String? country;
  String? coverUrl;
  String accountType;
  String? creatorCategory;
  String? creatorLabel;
  bool isMusicArtist;
  bool isDeveloper;
  bool isStreamer;
  String role;
  bool online;
  int followingCount;
  int postsCount;
  final DateTime? createdAt;

  /// viewed_at / requested_at / blocked_at según la lista.
  final DateTime? extraDate;

  /// Perfil marcado +18 o con contenido explícito (moderación).
  bool isAdult;

  /// `adult` (+18) o `explicit` (contenido explícito).
  String? adultLabel;

  bool get isStaffRole => role == 'moderator' || role == 'admin';

  /// Creador: tiene listas de reproducción y no publica hilos.
  bool get isCreator => accountType == 'creator';
}

class Profile {
  Profile({
    required this.user,
    this.isOwn = false,
    this.isBlocked = false,
    this.canView = true,
    this.conversationId,
    this.messageBlockedReason,
    this.storiesActive = false,
    this.storiesUnseen = false,
    this.webUrl = '',
    this.details,
    this.note,
    this.collaborator,
    this.alerts = false,
    this.activeLive,
    this.adultGate = false,
  });

  factory Profile.fromJson(Json j) {
    final message = asMap(j['message']);
    final stories = asMap(j['stories']);
    final user = User.fromJson(j);
    return Profile(
      alerts: asBool(j['alerts']),
      collaborator: j['collaborator'] is Map ? CollaboratorOffer.fromJson(asMap(j['collaborator'])) : null,
      details: j['details'] is Map ? ProfileDetails.fromJson(asMap(j['details'])) : null,
      user: user,
      isOwn: asBool(j['is_own']),
      isBlocked: asBool(j['is_blocked']),
      canView: j['can_view'] == null ? true : asBool(j['can_view']),
      conversationId: asIntOrNull(message['conversation_id']),
      messageBlockedReason: asStrOrNull(message['blocked_reason']),
      storiesActive: asBool(stories['active']),
      storiesUnseen: asBool(stories['unseen']),
      webUrl: asStr(j['web_url']),
      note: Note.maybe(j['note']),
      activeLive: j['active_live'] is Map ? ActiveLiveSummary.fromJson(asMap(j['active_live'])) : null,
      adultGate: asBool(j['adult_gate']) || user.isAdult,
    );
  }

  /// Nota de 6 horas visible para quien mira (la propia en el perfil propio).
  Note? note;

  final User user;
  final bool isOwn;
  bool isBlocked;
  final bool canView;
  final int? conversationId;
  final String? messageBlockedReason;
  final bool storiesActive;
  final bool storiesUnseen;
  final String webUrl;

  /// Datos personales que esa persona deja ver a quien mira (null si está bloqueada).
  ProfileDetails? details;

  /// Plan de colaborador y acceso de quien mira (null si no es colaboradora y no hay acceso vigente).
  CollaboratorOffer? collaborator;

  /// La campana del perfil: avisos cuando esta cuenta publica, comparte una nota o sube una historia.
  bool alerts;

  /// Live activo de esta cuenta (espectadores pueden unirse).
  final ActiveLiveSummary? activeLive;

  /// Pedir confirmación +18 / explícito al abrir el perfil (una vez por autor).
  final bool adultGate;
}

/// Resumen de live activo en el perfil (`active_live`).
class ActiveLiveSummary {
  ActiveLiveSummary({required this.id, this.title, this.likes = 0, this.startedAt});

  factory ActiveLiveSummary.fromJson(Json j) => ActiveLiveSummary(
        id: asInt(j['id']),
        title: asStrOrNull(j['title']),
        likes: asInt(j['likes']),
        startedAt: asStrOrNull(j['started_at']),
      );

  final int id;
  final String? title;
  final int likes;
  final String? startedAt;
}

/// Regalo del catálogo o de «Mis regalos» (gifts). [quantity] y [paid] solo en «Mis regalos».
class GiftItem {
  GiftItem({required this.id, required this.name, this.kind = 'sticker', required this.mediaUrl, this.width = 0, this.height = 0, this.price, this.quantity = 0, this.paid});

  factory GiftItem.fromJson(Json j) => GiftItem(
        id: asInt(j['id']),
        name: asStr(j['name']),
        kind: asStr(j['kind'], 'sticker'),
        mediaUrl: asStr(j['media_url']),
        width: asInt(j['width']),
        height: asInt(j['height']),
        price: Money.maybe(j['price']),
        quantity: asInt(j['quantity']),
        paid: Money.maybe(j['paid']),
      );

  final int id;
  final String name;
  final String kind;
  final String mediaUrl;
  final int width;
  final int height;
  final Money? price;
  final int quantity;
  final Money? paid;

  Gif get media => Gif(id: '$id', kind: kind, url: mediaUrl, width: width, height: height, title: name);
}

/// Categoría del catálogo de regalos (las sin categoría llegan en «Otros», id 0).
class GiftCategory {
  GiftCategory({required this.id, required this.name, required this.gifts});

  factory GiftCategory.fromJson(Json j) => GiftCategory(id: asInt(j['id']), name: asStr(j['name']), gifts: asList(j['gifts'], GiftItem.fromJson));

  final int id;
  final String name;
  final List<GiftItem> gifts;
}

/// Importe en USD de la API: centavos y el texto ya formateado («US$ 5,00»).
class Money {
  const Money(this.cents, this.formatted);

  factory Money.fromJson(dynamic j) {
    final m = asMap(j);
    return Money(asInt(m['cents']), asStr(m['formatted']));
  }

  static Money? maybe(dynamic j) => j is Map ? Money.fromJson(j) : null;

  /// Importe calculado en la app, con el mismo formato que el servidor: «US$ 4,00» o «US$4.00».
  factory Money.local(int cents) {
    final en = Lang.instance.en;
    final whole = '${cents.abs() ~/ 100}'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => en ? ',' : '.');
    final dec = (cents.abs() % 100).toString().padLeft(2, '0');
    final sign = cents < 0 ? '−' : '';
    // Inglés: US$4.00 · español/portugués: US$ 4,00
    return Money(cents, en ? '${sign}US\$$whole.$dec' : '${sign}US\$ $whole,$dec');
  }

  /// «12», «12.5» o «12,50» (como lo acepta el servidor) en centavos; null si no es un importe.
  static int? parseCents(String text) {
    final m = RegExp(r'^(\d{1,7})(?:[.,](\d{1,2}))?$').firstMatch(text.trim());
    if (m == null) return null;
    return int.parse(m.group(1)!) * 100 + int.parse((m.group(2) ?? '0').padRight(2, '0'));
  }

  /// Comisión de TREVIX sobre una compra, con el mismo redondeo que el servidor.
  static int commission(int cents, int percent) => (cents * percent + 50) ~/ 100;

  final int cents;
  final String formatted;

  /// Para un campo de texto: «12.50» o «12».
  String get plain => cents % 100 == 0 ? '${cents ~/ 100}' : (cents / 100).toStringAsFixed(2);
}

/// Campo «collaborator» de users/{username}.
class CollaboratorOffer {
  CollaboratorOffer({
    this.accepting = false,
    this.price,
    this.days,
    this.description,
    this.exclusivePosts = 0,
    this.accessUntil,
    this.isOwner = false,
  });

  factory CollaboratorOffer.fromJson(Json j) => CollaboratorOffer(
        accepting: asBool(j['accepting']),
        price: Money.maybe(j['price']),
        days: asIntOrNull(j['days']),
        description: asStrOrNull(j['description']),
        exclusivePosts: asInt(j['exclusive_posts']),
        accessUntil: asDate(j['access_until']),
        isOwner: asBool(j['is_owner']),
      );

  final bool accepting;
  final Money? price;
  final int? days;
  final String? description;
  final int exclusivePosts;
  DateTime? accessUntil;
  final bool isOwner;

  bool get hasAccess => accessUntil != null && accessUntil!.isAfter(DateTime.now());
}

class ProfileLink {
  ProfileLink({required this.title, required this.url});

  factory ProfileLink.fromJson(Json j) => ProfileLink(title: asStr(j['title']), url: asStr(j['url']));

  final String title;
  final String url;

  Json toJson() => {'title': title, 'url': url};
}

class ProfileContact {
  ProfileContact({required this.type, required this.value, this.label = '', this.url});

  factory ProfileContact.fromJson(Json j) =>
      ProfileContact(type: asStr(j['type']), value: asStr(j['value']), label: asStr(j['label']), url: asStrOrNull(j['url']));

  final String type;
  final String value;
  final String label;
  final String? url;

  Json toJson() => {'type': type, 'value': value};
}

/// Datos personales del perfil (GET me/details y el campo «details» de users/{username}). Lo que no se
/// puede ver según el público elegido llega como null.
class ProfileDetails {
  ProfileDetails({
    this.city,
    this.hometown,
    this.relationshipStatus,
    this.relationshipLabel,
    this.gender,
    this.genderLabel,
    this.birthDay,
    this.birthMonth,
    this.birthYear,
    this.interests = const [],
    this.links = const [],
    this.contacts = const [],
    this.song,
    this.audience,
    this.showBirthYear = false,
  });

  factory ProfileDetails.fromJson(Json j) {
    final birthday = asMapOrNull(j['birthday']);
    return ProfileDetails(
      city: asStrOrNull(j['city']),
      hometown: asStrOrNull(j['hometown']),
      relationshipStatus: asStrOrNull(j['relationship_status']),
      relationshipLabel: asStrOrNull(j['relationship_label']),
      gender: asStrOrNull(j['gender']),
      genderLabel: asStrOrNull(j['gender_label']),
      birthDay: birthday == null ? null : asIntOrNull(birthday['day']),
      birthMonth: birthday == null ? null : asIntOrNull(birthday['month']),
      birthYear: birthday == null ? null : asIntOrNull(birthday['year']),
      interests: j['interests'] is List ? (j['interests'] as List).map((e) => '$e').toList() : const [],
      links: asList(j['links'], ProfileLink.fromJson),
      contacts: asList(j['contacts'], ProfileContact.fromJson),
      song: j['song'] is Map ? Song.fromJson(asMap(j['song'])) : null,
      audience: asStrOrNull(j['details_audience']),
      showBirthYear: asBool(j['show_birth_year']),
    );
  }

  final String? city;
  final String? hometown;
  final String? relationshipStatus;
  final String? relationshipLabel;
  final String? gender;
  final String? genderLabel;
  final int? birthDay;
  final int? birthMonth;
  final int? birthYear;
  final List<String> interests;
  final List<ProfileLink> links;
  final List<ProfileContact> contacts;
  Song? song;

  /// Solo en la propia cuenta: quién ve los datos personales y si se muestra el año de nacimiento.
  final String? audience;
  final bool showBirthYear;

  bool get hasBirthday => birthDay != null && birthMonth != null;

  bool get hasAbout => city != null || hometown != null || relationshipLabel != null || genderLabel != null || hasBirthday || contacts.isNotEmpty;
}

/// Opción de un selector (clave de la API y su etiqueta en español).
class Choice {
  const Choice(this.key, this.label);

  factory Choice.fromJson(Json j) => Choice(asStr(j['key']), asStr(j['label']));

  final String key;
  final String label;
}

class Counts {
  Counts({this.notifications = 0, this.followRequests = 0, this.messages = 0});

  factory Counts.fromJson(Json j) => Counts(
        notifications: asInt(j['notifications']),
        followRequests: asInt(j['follow_requests']),
        messages: asInt(j['messages']),
      );

  final int notifications;
  final int followRequests;
  final int messages;

  int get activity => notifications + followRequests;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Counts && notifications == other.notifications && followRequests == other.followRequests && messages == other.messages;

  @override
  int get hashCode => Object.hash(notifications, followRequests, messages);
}

class Me {
  Me({
    required this.user,
    required this.email,
    this.emailVerified = false,
    this.birthDate,
    this.isStaff = false,
    this.collaboratorActive = false,
    this.locale,
    this.restriction,
    required this.settings,
    required this.counts,
  });

  factory Me.fromJson(Json j) => Me(
        user: User.fromJson(j),
        email: asStr(j['email']),
        emailVerified: asBool(j['email_verified']),
        birthDate: asStrOrNull(j['birth_date']),
        isStaff: asBool(j['is_staff']),
        collaboratorActive: asBool(j['collaborator_active']),
        locale: asStrOrNull(j['locale']),
        restriction: asMapOrNull(j['restriction']),
        settings: asMap(j['settings']),
        counts: Counts.fromJson(asMap(j['counts'])),
      );

  final User user;
  final String email;
  final bool emailVerified;
  final String? birthDate;
  final bool isStaff;

  /// Plan de colaborador activo: puede publicar para «Suscriptores».
  final bool collaboratorActive;

  /// Idioma elegido en la cuenta (`es`, `en` o null si nunca se eligió).
  final String? locale;

  /// Restricción parcial activa (motivo, hasta cuándo, partes bloqueadas).
  final Json? restriction;
  final Json settings;
  Counts counts;

  int get id => user.id;
  String get username => user.username;
  bool get isAdmin => user.role == 'admin';
  bool setting(String key) => asBool(settings[key]);
  String get messagePrivacy => asStr(settings['message_privacy'], 'everyone');
  String get connectionsPrivacy => asStr(settings['connections_privacy'], 'everyone');
}

class Media {
  Media({
    this.id,
    required this.type,
    required this.url,
    this.alt = '',
    this.width,
    this.height,
    this.posterUrl,
    this.duration,
    this.filter,
    this.songSync = false,
  });

  factory Media.fromJson(Json j) => Media(
        id: asIntOrNull(j['id']),
        type: asStr(j['type'], 'image'),
        url: asStr(j['url']),
        alt: asStr(j['alt']),
        width: asIntOrNull(j['width']),
        height: asIntOrNull(j['height']),
        posterUrl: asStrOrNull(j['poster_url']),
        duration: asIntOrNull(j['duration']),
        filter: asStrOrNull(j['filter']),
        songSync: asBool(j['song_sync']),
      );

  /// Id en post_media (para quitar la foto al editar).
  final int? id;

  /// Filtro de color con el que se muestra (cámara de reels y fotos con filtro).
  final String? filter;

  /// Video grabado sobre la canción de la publicación: sin sonido propio, la canción suena a su compás desde el inicio
  /// del fragmento.
  final bool songSync;

  final String type;
  final String url;
  final String alt;
  final int? width;
  final int? height;

  /// Miniatura del video (los videos antiguos no la tienen: se usa su primer fotograma).
  final String? posterUrl;

  /// Duración del video en segundos, si se conoce.
  final int? duration;

  bool get isVideo => type == 'video';
  bool get isPortrait => width != null && height != null && height! > width!;

  double get aspect {
    final w = width, h = height;
    if (w == null || h == null || w <= 0 || h <= 0) return isVideo ? 16 / 9 : 1;
    return (w / h).clamp(0.6, 1.9);
  }
}

class Song {
  Song({
    required this.id,
    this.available = true,
    this.title = '',
    this.featuring,
    this.lyrics = '',
    this.genre = 'other',
    this.genreLabel = '',
    this.isExplicit = false,
    this.duration = 0,
    this.audioUrl = '',
    this.coverUrl,
    this.usesCount = 0,
    this.publishedAt,
    this.artist,
    this.webUrl = '',
    this.clipStart,
    this.clipEnd,
    this.source = 'trevix',
    this.sourceLabel = 'TREVIX',
    this.externalUrl,
    this.originPostId,
    this.coverCustom = false,
    this.libraryEligible = true,
  });

  factory Song.fromJson(Json j) {
    final clip = asMapOrNull(j['clip']);
    return Song(
      id: asInt(j['id']),
      available: j['available'] == null ? true : asBool(j['available']),
      title: asStr(j['title']),
      featuring: asStrOrNull(j['featuring']),
      lyrics: asStr(j['lyrics']),
      genre: asStr(j['genre'], 'other'),
      genreLabel: asStr(j['genre_label']),
      isExplicit: asBool(j['is_explicit']),
      duration: asInt(j['duration']),
      audioUrl: asStr(j['audio_url']),
      coverUrl: asStrOrNull(j['cover_url']),
      usesCount: asInt(j['uses_count']),
      publishedAt: asDate(j['published_at']),
      artist: j['artist'] is Map ? User.fromJson(asMap(j['artist'])) : null,
      webUrl: asStr(j['web_url']),
      clipStart: clip == null ? null : asInt(clip['start']),
      clipEnd: clip == null ? null : asInt(clip['end']),
      source: asStr(j['source'], 'trevix'),
      sourceLabel: asStr(j['source_label'], 'TREVIX'),
      externalUrl: asStrOrNull(j['external_url']),
      originPostId: asIntOrNull(j['origin_post_id']),
      coverCustom: asBool(j['cover_custom']),
      libraryEligible: j['library_eligible'] == null ? true : asBool(j['library_eligible']),
    );
  }

  final int id;
  final bool available;
  final String title;
  final bool libraryEligible;

  /// Sonido original con portada subida por quien lo publicó (si no, la portada es el póster del video).
  final bool coverCustom;

  /// Sonido original: la publicación con el video del que sale (null si el video ya se borró).
  final int? originPostId;
  final String? featuring;
  final String lyrics;
  final String genre;
  final String genreLabel;
  final bool isExplicit;
  final int duration;
  final String audioUrl;
  final String? coverUrl;
  final int usesCount;
  final DateTime? publishedAt;
  final User? artist;
  final String webUrl;
  final int? clipStart;
  final int? clipEnd;

  /// trevix (artista de la comunidad) | audius | freetouse (catálogos externos, sin perfil en TREVIX) | original.
  final String source;
  final String sourceLabel;
  final String? externalUrl;

  bool get hasClip => clipStart != null && clipEnd != null;
  bool get isExternal => source == 'audius' || source == 'freetouse';

  /// Sonido original: el audio de un video publicado en TREVIX, a nombre de quien lo subió.
  bool get isOriginal => source == 'original';

  /// Aún con el nombre por defecto: no debe listarse en la biblioteca.
  bool get isUntitledOriginal {
    if (!isOriginal) return false;
    if (!libraryEligible) return true;
    final t = title.trim().toLowerCase();
    if (t.isEmpty) return true;
    return t == tr('Sonido original').trim().toLowerCase() || t == 'original sound' || t == 'sonido original';
  }

  /// Atribución que exigen los catálogos externos.
  String get credit => source == 'freetouse'
      ? tr('Música: «{title}» de {artist} — Free To Use (freetouse.com)', {'title': title, 'artist': artist?.displayName ?? ''})
      : tr('Música de {artist} en {source}', {'artist': artist?.displayName ?? '', 'source': sourceLabel});

  /// Copia con el fragmento [start, start + length] (como mucho hasta el final de la canción).
  Song withClip(int start, [int length = 30]) => Song(
        id: id,
        available: available,
        title: title,
        featuring: featuring,
        genre: genre,
        genreLabel: genreLabel,
        isExplicit: isExplicit,
        duration: duration,
        audioUrl: audioUrl,
        coverUrl: coverUrl,
        usesCount: usesCount,
        publishedAt: publishedAt,
        artist: artist,
        webUrl: webUrl,
        clipStart: start,
        clipEnd: start + length > duration ? duration : start + length,
        source: source,
        sourceLabel: sourceLabel,
        externalUrl: externalUrl,
        originPostId: originPostId,
        coverCustom: coverCustom,
        libraryEligible: libraryEligible,
      );

  String get artistLine {
    final name = artist?.displayName ?? '';
    final feat = featuring;
    final line = feat == null || feat.isEmpty ? name : '$name · feat. $feat';
    return isExternal ? '$line · $sourceLabel' : line;
  }
}

/// Pista de un catálogo externo (Audius o Free To Use) antes de elegirla: al usarla se importa como [Song].
class CatalogTrack {
  CatalogTrack({
    required this.source,
    required this.sourceLabel,
    required this.externalId,
    required this.title,
    this.artist = '',
    this.genreLabel = '',
    this.duration = 0,
    this.previewUrl = '',
    this.coverUrl,
    this.pageUrl,
  });

  factory CatalogTrack.fromJson(Json j) => CatalogTrack(
        source: asStr(j['source']),
        sourceLabel: asStr(j['source_label']),
        externalId: asStr(j['external_id']),
        title: asStr(j['title']),
        artist: asStr(j['artist']),
        genreLabel: asStr(j['genre_label']),
        duration: asInt(j['duration']),
        previewUrl: asStr(j['preview_url']),
        coverUrl: asStrOrNull(j['cover_url']),
        pageUrl: asStrOrNull(j['page_url']),
      );

  final String source;
  final String sourceLabel;
  final String externalId;
  final String title;
  final String artist;
  final String genreLabel;
  final int duration;
  final String previewUrl;
  final String? coverUrl;
  final String? pageUrl;

  String get playKey => 'cat:$source:$externalId';

  /// Canción provisional para escuchar la pista en el reproductor antes de importarla.
  Song get preview => Song(
        id: 0,
        title: title,
        duration: duration,
        audioUrl: previewUrl,
        coverUrl: coverUrl,
        genreLabel: genreLabel,
        source: source,
        sourceLabel: sourceLabel,
      );
}

/// Elemento del catálogo único (music/browse): una canción que ya se puede usar o una pista externa por importar.
class CatalogEntry {
  CatalogEntry({required this.source, this.song, this.track});

  factory CatalogEntry.fromJson(Json j) => CatalogEntry(
        source: asStr(j['source'], 'trevix'),
        song: j['song'] is Map ? Song.fromJson(asMap(j['song'])) : null,
        track: j['track'] is Map ? CatalogTrack.fromJson(asMap(j['track'])) : null,
      );

  final String source;
  final Song? song;
  final CatalogTrack? track;

  String get key => song != null ? 'song:${song!.id}' : 'cat:$source:${track?.externalId}';
}

/// GIF o sticker de GIPHY (en comentarios y mensajes).
class Gif {
  Gif({
    required this.id,
    this.kind = 'gif',
    required this.url,
    this.width = 0,
    this.height = 0,
    this.title = '',
    this.animation,
    this.motion,
  });

  factory Gif.fromJson(Json j) => Gif(
        id: asStr(j['id']),
        kind: asStr(j['kind'], 'gif'),
        url: asStr(j['url']),
        width: asInt(j['width']),
        height: asInt(j['height']),
        title: asStr(j['title']),
        animation: asStrOrNull(j['animation']),
        motion: asStrOrNull(j['motion']),
      );

  static Gif? maybe(dynamic v) {
    if (v is! Map) return null;
    final gif = Gif.fromJson(asMap(v));
    return gif.url.isEmpty ? null : gif;
  }

  final String id;
  final String kind;
  final String url;
  final int width;
  final int height;
  final String title;
  final String? animation;
  final String? motion;

  bool get isSticker => kind == 'sticker';
  double get aspect => width > 0 && height > 0 ? (width / height).clamp(0.4, 2.5).toDouble() : 1;
}

/// Nota de voz de un mensaje.
class VoiceNote {
  VoiceNote({required this.url, this.duration = 0});

  static VoiceNote? maybe(dynamic v) {
    if (v is! Map) return null;
    final url = asStr(v['url']);
    return url.isEmpty ? null : VoiceNote(url: url, duration: asInt(v['duration']));
  }

  final String url;
  final int duration;
}

class OwnSong {
  OwnSong({
    required this.id,
    required this.title,
    this.featuring,
    this.genreLabel = '',
    this.isExplicit = false,
    this.status = 'pending',
    this.statusLabel = '',
    this.duration = 0,
    this.sizeBytes = 0,
    this.audioUrl = '',
    this.coverUrl,
    this.reviewNote,
    this.createdAt,
    this.publishedAt,
    this.usesTotal = 0,
    this.usesPosts = 0,
    this.usesStories = 0,
    this.usesMessages = 0,
    this.actions = const [],
  });

  factory OwnSong.fromJson(Json j) {
    final uses = asMap(j['uses']);
    return OwnSong(
      id: asInt(j['id']),
      title: asStr(j['title']),
      featuring: asStrOrNull(j['featuring']),
      genreLabel: asStr(j['genre_label']),
      isExplicit: asBool(j['is_explicit']),
      status: asStr(j['status'], 'pending'),
      statusLabel: asStr(j['status_label']),
      duration: asInt(j['duration']),
      sizeBytes: asInt(j['size_bytes']),
      audioUrl: asStr(j['audio_url']),
      coverUrl: asStrOrNull(j['cover_url']),
      reviewNote: asStrOrNull(j['review_note']),
      createdAt: asDate(j['created_at']),
      publishedAt: asDate(j['published_at']),
      usesTotal: asInt(uses['total']),
      usesPosts: asInt(uses['posts']),
      usesStories: asInt(uses['stories']),
      usesMessages: asInt(uses['messages']),
      actions: j['actions'] is List ? (j['actions'] as List).map((e) => '$e').toList() : const [],
    );
  }

  final int id;
  final String title;
  final String? featuring;
  final String genreLabel;
  final bool isExplicit;
  final String status;
  final String statusLabel;
  final int duration;
  final int sizeBytes;
  final String audioUrl;
  final String? coverUrl;
  final String? reviewNote;
  final DateTime? createdAt;
  final DateTime? publishedAt;
  final int usesTotal;
  final int usesPosts;
  final int usesStories;
  final int usesMessages;
  final List<String> actions;
}

class PostListing {
  PostListing({
    required this.title,
    required this.productCategory,
    required this.priceCents,
    this.currency = 'COP',
    this.contactType = 'message',
    this.contactValue,
    this.location,
  });

  factory PostListing.fromJson(Json j) => PostListing(
        title: asStr(j['title']),
        productCategory: asStr(j['product_category']),
        priceCents: asInt(j['price_cents']),
        currency: asStr(j['currency'], 'COP'),
        contactType: asStr(j['contact_type'], 'message'),
        contactValue: asStrOrNull(j['contact_value']),
        location: PostPlace.maybe(j['location']),
      );

  final String title;
  final String productCategory;
  final int priceCents;
  final String currency;
  final String contactType;
  final String? contactValue;
  final PostPlace? location;

  String get priceLabel => Money.local(priceCents).formatted;
}

class PostCommunity {
  PostCommunity({required this.id, required this.slug, required this.name, this.kind = 'club', this.canModerate = false});

  factory PostCommunity.fromJson(Json j) => PostCommunity(
        id: asInt(j['id']),
        slug: asStr(j['slug']),
        name: asStr(j['name']),
        kind: asStr(j['kind'], 'club'),
        canModerate: asBool(j['can_moderate']),
      );

  final int id;
  final String slug;
  final String name;
  final String kind;
  final bool canModerate;

  bool get isSales => kind == 'sales';
}

/// Evento publicado: portada, fecha, lugar y respuestas «Asistiré» / «Me interesa».
class EventInfo {
  EventInfo({
    required this.id,
    required this.title,
    this.description = '',
    this.place = '',
    this.startsAt,
    this.endsAt,
    this.coverUrl,
    this.going = 0,
    this.interested = 0,
    this.response,
    this.isPast = false,
    this.isOwner = false,
  });

  factory EventInfo.fromJson(Json j) => EventInfo(
        id: asInt(j['id']),
        title: asStr(j['title']),
        description: asStr(j['description']),
        place: asStr(j['place']),
        startsAt: asDate(j['starts_at']),
        endsAt: asDate(j['ends_at']),
        coverUrl: asStrOrNull(j['cover_url']),
        going: asInt(j['going_count']),
        interested: asInt(j['interested_count']),
        response: asStrOrNull(j['viewer_response']),
        isPast: asBool(j['is_past']),
        isOwner: asBool(j['is_owner']),
      );

  final int id;
  final String title;
  final String description;
  final String place;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final String? coverUrl;
  int going;
  int interested;
  String? response;
  final bool isPast;
  final bool isOwner;
}

/// Acontecimiento importante (nuevo trabajo, mudanza…): clave, texto e icono del servidor.
class LifeEvent {
  LifeEvent({required this.key, required this.label});

  static LifeEvent? maybe(dynamic v) => v is Map ? LifeEvent(key: asStr(v['key']), label: asStr(v['label'])) : null;

  final String key;
  final String label;
}

/// Lugar elegido al publicar (coordenadas redondeadas a ~100 m).
class PostPlace {
  PostPlace({required this.name, this.lat, this.lng});

  static PostPlace? maybe(dynamic v) {
    if (v is! Map || asStr(v['name']).isEmpty) return null;
    final lat = v['lat'], lng = v['lng'];
    return PostPlace(name: asStr(v['name']), lat: lat is num ? lat.toDouble() : null, lng: lng is num ? lng.toDouble() : null);
  }

  final String name;
  final double? lat;
  final double? lng;
}

class Post {
  Post({
    required this.id,
    required this.format,
    required this.body,
    required this.visibility,
    required this.createdAt,
    required this.isEdited,
    required this.user,
    this.community,
    this.media = const [],
    this.song,
    this.shared,
    this.sharedUnavailable = false,
    this.likes = 0,
    this.comments = 0,
    this.shares = 0,
    this.saves = 0,
    this.views,
    this.liked = false,
    this.saved = false,
    this.isAuthor = false,
    this.webUrl = '',
    this.background,
    this.lifeEvent,
    this.place,
    this.gif,
    this.event,
    this.featured = false,
    this.pinned = false,
    this.isAdult = false,
    this.adultLabel,
    this.locked = false,
    this.adultGate = false,
    this.spoiler = false,
    this.temporary = false,
    this.expiresAt,
    this.archived = false,
    this.subscribePrice,
    this.subscribeDays,
    this.poll,
    this.listing,
    this.live,
    this.xmas,
  });

  factory Post.fromJson(Json j) {
    final counts = asMap(j['counts']);
    final viewer = asMap(j['viewer']);
    final subscribe = asMap(j['subscribe']);
    final labelRaw = asStr(j['adult_label']);
    return Post(
      isAdult: asBool(j['is_adult']),
      adultLabel: labelRaw == 'explicit' || labelRaw == 'adult' ? labelRaw : (asBool(j['is_adult']) ? 'adult' : null),
      locked: asBool(j['locked']),
      adultGate: asBool(j['adult_gate']) || (asBool(j['is_adult']) && !asBool(viewer['is_author'])),
      spoiler: asBool(j['spoiler']),
      temporary: asBool(j['temporary']),
      expiresAt: asDate(j['expires_at']),
      archived: asBool(j['archived']),
      subscribePrice: Money.maybe(subscribe['price']),
      subscribeDays: asIntOrNull(subscribe['days']),
      poll: j['poll'] is Map ? PostPoll.fromJson(asMap(j['poll'])) : null,
      id: asInt(j['id']),
      format: asStr(j['format'], 'post'),
      body: asStr(j['body']),
      visibility: asStr(j['visibility'], 'public'),
      createdAt: asDate(j['created_at']),
      isEdited: asBool(j['is_edited']),
      user: User.fromJson(asMap(j['user'])),
      community: j['community'] is Map ? PostCommunity.fromJson(asMap(j['community'])) : null,
      media: asList(j['media'], Media.fromJson),
      song: j['song'] is Map ? Song.fromJson(asMap(j['song'])) : null,
      shared: j['shared'] is Map ? Post.fromJson(asMap(j['shared'])) : null,
      sharedUnavailable: asBool(j['shared_unavailable']),
      likes: asInt(counts['likes']),
      comments: asInt(counts['comments']),
      shares: asInt(counts['shares']),
      saves: asInt(counts['saves']),
      views: asIntOrNull(counts['views']),
      liked: asBool(viewer['liked']),
      saved: asBool(viewer['saved']),
      isAuthor: asBool(viewer['is_author']),
      webUrl: asStr(j['web_url']),
      background: asStrOrNull(j['background']),
      lifeEvent: LifeEvent.maybe(j['life_event']),
      place: PostPlace.maybe(j['location']),
      gif: Gif.maybe(j['gif']),
      event: j['event'] is Map ? EventInfo.fromJson(asMap(j['event'])) : null,
      featured: asBool(j['featured']),
      pinned: asBool(j['pinned']),
      listing: j['listing'] is Map ? PostListing.fromJson(asMap(j['listing'])) : null,
      live: j['live'] is Map ? ActiveLiveSummary.fromJson(asMap(j['live'])) : null,
      xmas: j['xmas'] is Map ? PostXmas.fromJson(asMap(j['xmas'])) : null,
    );
  }

  final PostListing? listing;

  /// Publicación de un árbol de REGALOS DE NAVIDAD (tarjeta festiva que abre el árbol 3D).
  final PostXmas? xmas;

  /// Post de anuncio de un live activo (CTA «Entrar al vivo»).
  final ActiveLiveSummary? live;

  final String? background;
  final LifeEvent? lifeEvent;
  final PostPlace? place;
  final Gif? gif;
  final EventInfo? event;
  bool featured;

  /// Publicación anclada en el perfil de su autor.
  bool pinned;

  /// Contenido para adultos (+18): el servidor no se lo envía a los menores de edad.
  final bool isAdult;

  /// `adult` (+18) o `explicit` (contenido explícito).
  final String? adultLabel;

  /// Publicación de suscriptores sin acceso: el medio va bloqueado con banner Suscríbete.
  bool locked;

  /// Pedir confirmación «Mirar» antes de mostrar el medio +18 (una vez por autor en el cliente).
  final bool adultGate;

  /// Texto e imagen ocultos con partículas hasta que se tocan.
  final bool spoiler;

  /// Se archiva a las 24 horas. Las respuestas solo las ve el autor.
  final bool temporary;
  final DateTime? expiresAt;
  final bool archived;

  final Money? subscribePrice;
  final int? subscribeDays;

  /// Encuesta (la pregunta es el texto); se reemplaza al votar.
  PostPoll? poll;

  final int id;
  final String format;
  final String body;
  final String visibility;
  final DateTime? createdAt;
  final bool isEdited;
  final User user;
  final PostCommunity? community;
  final List<Media> media;
  final Song? song;
  final Post? shared;
  final bool sharedUnavailable;
  int likes;
  int comments;
  int shares;
  int saves;

  /// Personas que la vieron; solo llega en las publicaciones propias (nadie más ve este número).
  final int? views;
  bool liked;
  bool saved;
  final bool isAuthor;
  final String webUrl;

  bool get isThread => format == 'thread';
  bool get isShare => shared != null || sharedUnavailable;
  bool get hasVideo => media.any((m) => m.isVideo);
}

/// Árbol de Navidad enlazado a una publicación (sin nada secreto: solo cuántos regalos tiene).
class PostXmas {
  const PostXmas({required this.treeId, this.giftsCount = 0, this.seasonYear = 0, this.status = ''});

  factory PostXmas.fromJson(Json j) => PostXmas(
        treeId: asInt(j['tree_id']),
        giftsCount: asInt(j['gifts_count']),
        seasonYear: asInt(j['season_year']),
        status: asStr(j['status']),
      );

  final int treeId;
  final int giftsCount;
  final int seasonYear;

  /// active · opening · upcoming · disabled
  final String status;
}

class PollOption {
  PollOption({required this.id, required this.label, this.votes, this.percent});

  factory PollOption.fromJson(Json j) =>
      PollOption(id: asInt(j['id']), label: asStr(j['label']), votes: asIntOrNull(j['votes']), percent: asIntOrNull(j['percent']));

  final int id;
  final String label;

  /// null hasta que se ven los resultados.
  final int? votes;
  final int? percent;
}

/// Encuesta dentro de un mensaje de chat.
class ChatPoll {
  ChatPoll({required this.question, required this.options, this.total = 0, this.viewerVote});

  static ChatPoll? maybe(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    final opts = asList(j['options'], (e) {
      final m = asMap(e);
      return ChatPollOption(
        index: asInt(m['index']),
        text: asStr(m['text']),
        votes: asInt(m['votes']),
        percent: asInt(m['percent']),
      );
    });
    if (asStr(j['question']).isEmpty || opts.length < 2) return null;
    return ChatPoll(question: asStr(j['question']), options: opts, total: asInt(j['total']), viewerVote: asIntOrNull(j['viewer_vote']));
  }

  final String question;
  List<ChatPollOption> options;
  int total;
  int? viewerVote;
}

class ChatPollOption {
  ChatPollOption({required this.index, required this.text, this.votes = 0, this.percent = 0});

  final int index;
  final String text;
  int votes;
  int percent;
}

/// Encuesta publicada como post: de 2 a 4 respuestas y un voto por persona.
class PostPoll {
  PostPoll({required this.options, this.total = 0, this.endsAt, this.ended = false, this.viewerVote, this.showResults = false});

  factory PostPoll.fromJson(Json j) => PostPoll(
        options: asList(j['options'], PollOption.fromJson),
        total: asInt(j['total']),
        endsAt: asDate(j['ends_at']),
        ended: asBool(j['ended']),
        viewerVote: asIntOrNull(j['viewer_vote']),
        showResults: asBool(j['show_results']),
      );

  final List<PollOption> options;
  final int total;
  final DateTime? endsAt;
  final bool ended;
  final int? viewerVote;
  final bool showResults;
}

/// Lista de reproducción de reels de un creador de contenido (los videos van en el orden en que se agregaron).
class Playlist {
  Playlist({
    required this.id,
    required this.title,
    this.description = '',
    this.count = 0,
    this.coverUrl,
    required this.user,
    this.isOwn = false,
    this.hasPost,
    this.webUrl = '',
  });

  factory Playlist.fromJson(Json j) => Playlist(
        id: asInt(j['id']),
        title: asStr(j['title']),
        description: asStr(j['description']),
        count: asInt(j['count']),
        coverUrl: asStrOrNull(j['cover_url']),
        user: User.fromJson(asMap(j['user'])),
        isOwn: asBool(j['is_own']),
        hasPost: j['has_post'] == null ? null : asBool(j['has_post']),
        webUrl: asStr(j['web_url']),
      );

  final int id;
  final String title;
  final String description;
  final int count;
  final String? coverUrl;
  final User user;
  final bool isOwn;

  /// Al elegir listas para un video: si ya lo tiene.
  final bool? hasPost;
  final String webUrl;
}

class CommentMedia {
  CommentMedia({required this.url, this.width = 0, this.height = 0});

  static CommentMedia? maybe(dynamic v) => v is Map
      ? CommentMedia(url: asStr(v['url']), width: asInt(v['width']), height: asInt(v['height']))
      : null;

  final String url;
  final int width;
  final int height;
}

class Comment {
  Comment({
    required this.id,
    required this.postId,
    this.parentId,
    required this.body,
    this.isEdited = false,
    this.createdAt,
    required this.user,
    this.repliesCount = 0,
    List<Comment>? replies,
    this.canDelete = false,
    this.canEdit = false,
    this.gif,
    this.gift,
    this.media,
    this.likes = 0,
    this.dislikes = 0,
    this.reaction,
  }) : replies = replies ?? [];

  factory Comment.fromJson(Json j) => Comment(
        likes: asInt(j['likes_count']),
        dislikes: asInt(j['dislikes_count']),
        reaction: asStrOrNull(j['viewer_reaction']),
        id: asInt(j['id']),
        postId: asInt(j['post_id']),
        parentId: asIntOrNull(j['parent_id']),
        body: asStr(j['body']),
        isEdited: asBool(j['is_edited']),
        gif: Gif.maybe(j['gif']),
        gift: _commentGift(asMapOrNull(j['gift'])),
        media: CommentMedia.maybe(j['media']),
        createdAt: asDate(j['created_at']),
        user: User.fromJson(asMap(j['user'])),
        repliesCount: asInt(j['replies_count']),
        replies: asList(j['replies'], Comment.fromJson),
        canDelete: asBool(j['can_delete']),
        canEdit: asBool(j['can_edit']),
      );

  final int id;
  final int postId;
  final int? parentId;
  final String body;
  final bool isEdited;
  final DateTime? createdAt;
  final User user;
  int repliesCount;
  final List<Comment> replies;
  final CommentMedia? media;
  final bool canDelete;
  final bool canEdit;
  final Gif? gif;

  /// Regalo adjunto al comentario (sticker/GIF + precio).
  final GiftItem? gift;
  int likes;
  int dislikes;

  /// 'like', 'dislike' o null.
  String? reaction;

  static GiftItem? _commentGift(Json? g) {
    if (g == null || asStr(g['media_url']).isEmpty) return null;
    return GiftItem(
      id: asInt(g['id']),
      name: asStr(g['name']),
      kind: asStr(g['kind'], 'sticker'),
      mediaUrl: asStr(g['media_url']),
      width: asInt(g['width']),
      height: asInt(g['height']),
      price: Money.maybe(g['price']),
    );
  }
}

class NotificationItem {
  NotificationItem({
    required this.id,
    required this.type,
    this.actor,
    this.text = '',
    this.excerpt,
    this.thumbUrl,
    this.postId,
    this.songId,
    this.commentId,
    this.communityId,
    this.refId,
    this.entity,
    this.read = false,
    this.createdAt,
    this.content,
    this.group = 'activity',
    this.label = '',
    this.link = '',
    this.liveActive = false,
    this.joined = false,
    this.actions = const [],
    this.communityName,
    this.sensitive = false,
  });

  factory NotificationItem.fromJson(Json j) => NotificationItem(
        content: asStrOrNull(j['content']),
        group: asStr(j['group'], 'activity'),
        label: asStr(j['label']),
        link: asStr(j['link']),
        liveActive: asBool(j['live_active']),
        joined: asBool(j['joined']),
        actions: [for (final a in j['actions'] is List ? j['actions'] as List : const []) if (a != null) '$a'],
        communityName: asStrOrNull(j['community_name']),
        sensitive: asBool(j['sensitive']),
        entity: j['entity'] is Map ? asMap(j['entity']) : null,
        id: asInt(j['id']),
        type: asStr(j['type']),
        actor: j['actor'] is Map ? User.fromJson(asMap(j['actor'])) : null,
        text: asStr(j['text']),
        excerpt: asStrOrNull(j['excerpt']),
        thumbUrl: asStrOrNull(j['thumb_url']),
        postId: asIntOrNull(j['post_id']),
        songId: asIntOrNull(j['song_id']),
        commentId: asIntOrNull(j['comment_id']),
        communityId: asIntOrNull(j['community_id']),
        refId: asIntOrNull(j['ref_id']),
        read: asBool(j['read']),
        createdAt: asDate(j['created_at']),
      );

  final int id;
  final String type;
  final User? actor;
  final String text;
  final String? excerpt;
  final String? thumbUrl;
  final int? postId;
  final int? songId;
  final int? commentId;
  final int? communityId;
  final int? refId;

  /// Grupo o comunidad de un aviso de verificado: kind, id, name, avatar_url, slug, invite_code, verified.
  final Json? entity;
  bool read;
  final DateTime? createdAt;

  /// Tipo de contenido: photo, video, reel, album, poll, event, live…
  final String? content;

  /// activity, comments, follows, content, live, communities, suggestions o system.
  final String group;
  final String label;

  /// Destino calculado por el servidor (post.php?id=…).
  final String link;
  final bool liveActive;
  bool joined;
  List<String> actions;
  final String? communityName;
  final bool sensitive;

  bool get isMusic => type.startsWith('song_');
  bool get isEntityVerification => type.startsWith('entity_verification_');
  bool get isSuggestion => type.startsWith('suggest_');
  bool get isSystem => group == 'system' || (actor == null && entity == null && !isMusic);
  bool get isVideo => content == 'video' || content == 'reel';
  bool get isLive => type == 'live_started';
  bool get canDismiss => isSuggestion || (postId ?? 0) > 0;
  bool get canMute => actor != null && !isSystem;
  bool get accountStatus => link == 'appeals.php' || type == 'warning';
}

class Conversation {
  Conversation({
    required this.id,
    required this.user,
    this.available = true,
    this.blocked = false,
    this.online = false,
    this.lastSeenAt,
    this.unread = 0,
    this.muted = false,
    this.pinnedChat = false,
    this.favorite = false,
    this.spam = false,
    this.isPrivate = false,
    this.typing = false,
    this.preview = '',
    this.previewE2ee,
    this.lastMessageAt,
    this.partnerLastReadId = 0,
    this.partnerLastDeliveredId = 0,
    this.lastMessageId = 0,
    this.lastMessageMine = false,
    this.blockedReason,
    this.searchMatch,
    this.nickname,
    this.wallpaper = 'default',
    this.bubbleStyle = 'classic',
    this.disappearSeconds = 0,
    this.pinned = const [],
    this.options,
    this.blockedByMe = false,
    this.type = 'direct',
    this.theme = 'trevix',
    this.e2ee = false,
    this.ixChat = false,
    this.keyEpoch = 0,
    this.group,
    this.readStates = const [],
    this.petStreakDays = 0,
    this.petStreakOn = false,
    this.petActive = false,
    this.petStage,
  });

  factory Conversation.fromJson(Json j) {
    final type = asStrOrNull(j['type']) ?? 'direct';
    final available = j['available'] == null ? true : asBool(j['available']);
    final isGroup = type == 'group';
    if (isGroup) groupIds.add(asInt(j['id']));
    final lastSeenAt = asDate(j['last_seen_at']);
    final online = ChatPresence.resolveOnline(
      isGroup: isGroup,
      available: available,
      serverOnline: asBool(j['online']),
    );
    return Conversation(
        type: type,
        theme: asStrOrNull(j['theme']) ?? 'trevix',
        e2ee: asBool(j['e2ee']),
        ixChat: asBool(j['ix_chat']),
        keyEpoch: asInt(j['key_epoch']),
        group: j['group'] is Map ? GroupInfo.fromJson(asMap(j['group'])) : null,
        readStates: asList(j['read_states'], ReadState.fromJson),
        id: asInt(j['id']),
        user: User.fromJson(asMap(j['user'])),
        available: available,
        blocked: asBool(j['blocked']),
        online: online,
        lastSeenAt: lastSeenAt,
        unread: asInt(j['unread']),
        muted: asBool(j['muted']),
        pinnedChat: asBool(j['pinned_chat']),
        favorite: asBool(j['favorite']),
        spam: asBool(j['spam']),
        isPrivate: asBool(j['private']),
        typing: asBool(j['typing']),
        preview: asStr(j['preview']),
        previewE2ee: j['preview_e2ee'] is Map ? Map<String, dynamic>.from(asMap(j['preview_e2ee'])) : null,
        lastMessageAt: asDate(j['last_message_at']),
        partnerLastReadId: asInt(j['partner_last_read_id']),
        partnerLastDeliveredId: asInt(j['partner_last_delivered_id']),
        lastMessageId: asInt(j['last_message_id']),
        lastMessageMine: asBool(j['last_message_mine']),
        blockedReason: asStrOrNull(j['blocked_reason']),
        searchMatch: asStrOrNull(j['search_match']),
        nickname: asStrOrNull(j['nickname']),
        wallpaper: asStrOrNull(j['wallpaper']) ?? 'default',
        bubbleStyle: asStrOrNull(j['bubble_style']) ?? 'classic',
        disappearSeconds: asInt(j['disappear_seconds']),
        pinned: asList(j['pinned'], Message.fromJson),
        options: j['options'] is Map ? ChatOptions.fromJson(asMap(j['options'])) : null,
        blockedByMe: asBool(j['blocked_by_me']),
        petStreakDays: asInt(j['pet_streak_days']),
        petStreakOn: j.containsKey('pet_streak_on') ? asBool(j['pet_streak_on']) : asInt(j['pet_streak_days']) > 0,
        petActive: asBool(j['pet_active']) || asStrOrNull(j['pet_stage']) != null,
        petStage: asStrOrNull(j['pet_stage']) ?? (asBool(j['pet_active']) ? 'egg' : null),
      );
  }

  final int id;
  final User user;
  final bool available;
  final bool blocked;
  bool online;

  /// Última actividad del otro (para la franja «activos» de las últimas 24 h).
  DateTime? lastSeenAt;
  int unread;
  bool muted;

  /// En la bandeja de quien mira: fijado arriba, en favoritos y alguien escribiendo ahora mismo.
  bool pinnedChat;
  bool favorite;

  /// Chat directo apartado en la carpeta Spam.
  bool spam;

  /// Chat privado de quien mira: solo se ve con el PIN de los chats privados.
  final bool isPrivate;
  final bool typing;
  String preview;

  /// Cifrado del último mensaje para descifrar la vista previa en el teléfono.
  final Map<String, dynamic>? previewE2ee;
  final DateTime? lastMessageAt;
  int partnerLastReadId;
  final int partnerLastDeliveredId;
  final int lastMessageId;
  final bool lastMessageMine;
  final String? blockedReason;

  /// Texto del último mensaje que coincide con la búsqueda de chats.
  final String? searchMatch;

  /// Apodo de la otra persona (solo lo ve quien lo puso).
  String? nickname;
  String wallpaper;
  String bubbleStyle;
  int disappearSeconds;
  List<Message> pinned;
  final ChatOptions? options;

  /// Quien mira bloqueó a la otra persona (solo en el detalle de la conversación).
  final bool blockedByMe;

  /// «direct» o «group». En los grupos [user] es un usuario ficticio (id 0) con el nombre y la foto del grupo.
  final String type;

  /// Estilo del chat (colores de las burbujas), compartido por todos los participantes.
  String theme;

  /// Cifrado de extremo a extremo activo y época vigente de la clave.
  bool e2ee;

  /// Chat con IX (@ix1). @soport es la marca TREVIX y no es un chat de IX.
  final bool ixChat;
  int keyEpoch;
  GroupInfo? group;

  /// En los grupos: hasta dónde leyó cada participante (solo en el detalle).
  List<ReadState> readStates;

  /// Racha compartida (chats directos). 0 = apagada / rota / aún sin días.
  final int petStreakDays;

  /// Encendida hoy (ambos escribieron en el día local del iniciador).
  final bool petStreakOn;
  final bool petActive;
  final String? petStage;

  /// Conversaciones que se sabe que son grupos.
  static final Set<int> groupIds = {};

  bool get isGroup => type == 'group';

  /// Si quien mira puede hacer esto en el chat según los permisos del grupo.
  bool allows(String permission) => !isGroup || (group?.allows(permission) ?? true);

  /// Mascota activa aunque la racha aún sea 0 días.
  bool get hasPetStreak => !isGroup && (petStage != null || petActive);

  /// Huevo ya eclosionó (baby o ≥3 días): ahí sí se muestra ×días.
  bool get petHatched => petStage == 'baby' || petStreakDays >= 3;

  /// Mostrar fueguito en bandeja mientras haya mascota activa.
  bool get showPetStreakChip => hasPetStreak;

  String get title => isGroup
      ? (group?.title ?? user.displayName)
      : (nickname ?? '').isNotEmpty
          ? nickname!
          : user.displayName;
}

/// Datos del grupo para quien mira (el enlace de invitación solo llega a quien lo puede compartir).
class GroupInfo {
  GroupInfo({
    required this.title,
    this.description = '',
    this.avatarUrl,
    this.coverUrl,
    this.visibility = 'private',
    this.sendPolicy = 'all',
    this.isVerified = false,
    this.role = 'member',
    this.isAdmin = false,
    this.adminIds = const [],
    this.moderatorIds = const [],
    this.ownerId,
    this.historyVisible = false,
    this.hideActions = false,
    this.canShareOut = true,
    this.membersCount = 0,
    this.inviteUrl,
    this.inviteCode,
    this.permissions = defaultPermissions,
  });

  static const defaultPermissions = <String, bool>{
    'photos': true,
    'videos': true,
    'stickers': true,
    'voice': true,
    'polls': true,
    'link_previews': true,
    'reactions': true,
    'add_members': false,
    'pin_messages': true,
    'edit_info': false,
  };

  static Map<String, bool> parsePermissions(Object? raw) {
    final saved = raw is Map ? asMap(raw) : const <String, dynamic>{};
    return {for (final e in defaultPermissions.entries) e.key: saved.containsKey(e.key) ? asBool(saved[e.key]) : e.value};
  }

  factory GroupInfo.fromJson(Json j) => GroupInfo(
        permissions: parsePermissions(j['permissions']),
        title: asStr(j['title']),
        description: asStr(j['description']),
        avatarUrl: asStrOrNull(j['avatar_url']),
        coverUrl: asStrOrNull(j['cover_url']),
        visibility: asStr(j['visibility'], 'private'),
        sendPolicy: asStr(j['send_policy'], 'all') == 'admins' ? 'admins' : 'all',
        isVerified: asBool(j['is_verified']),
        role: asStr(j['role'], 'member'),
        isAdmin: asBool(j['is_admin']),
        adminIds: j['admin_ids'] is List ? (j['admin_ids'] as List).map(asInt).toList() : const <int>[],
        moderatorIds: j['moderator_ids'] is List ? (j['moderator_ids'] as List).map(asInt).toList() : const <int>[],
        ownerId: j['owner_id'] == null ? null : asInt(j['owner_id']),
        historyVisible: asBool(j['history_visible']),
        hideActions: asBool(j['hide_actions']),
        canShareOut: j['can_share_out'] == null ? true : asBool(j['can_share_out']),
        membersCount: asInt(j['members_count']),
        inviteUrl: asStrOrNull(j['invite_url']),
        inviteCode: asStrOrNull(j['invite_code']),
      );

  final String title;
  final String description;
  final String? avatarUrl;
  final String? coverUrl;
  final String visibility;

  /// `all` = todos escriben; `admins` = solo administradores.
  final String sendPolicy;
  final bool isVerified;
  final String role;
  final bool isAdmin;
  final List<int> adminIds;
  final List<int> moderatorIds;
  final int? ownerId;

  /// Los nuevos miembros ven los mensajes anteriores a su entrada.
  final bool historyVisible;

  /// No muestra en el chat los avisos de acciones del grupo.
  bool hideActions;

  /// En los privados solo los administradores sacan mensajes del grupo (reenviar fuera, compartir, guardar).
  final bool canShareOut;
  bool isUserAdmin(int uid) => adminIds.contains(uid);
  final int membersCount;
  final String? inviteUrl;
  final String? inviteCode;

  /// Lo que pueden hacer los miembros sin rol.
  Map<String, bool> permissions;

  bool allows(String key) {
    if (isAdmin) return true;
    if (isModerator && key != 'add_members' && key != 'edit_info') return true;
    return permissions[key] ?? defaultPermissions[key] ?? true;
  }

  bool get isPublic => visibility == 'public';
  bool get isOwner => role == 'owner';
  bool get isModerator => role == 'moderator';

  /// Administradores y moderadores: borran mensajes de otros, quitan miembros y aceptan solicitudes.
  bool get canModerate => isAdmin || isModerator;
  bool get onlyAdminsCanSend => sendPolicy == 'admins';

  /// Rol de un participante según los ids del grupo: `owner`, `admin`, `moderator` o `member`.
  String roleOf(int uid) {
    if (ownerId == uid) return 'owner';
    if (adminIds.contains(uid)) return 'admin';
    if (moderatorIds.contains(uid)) return 'moderator';
    return 'member';
  }
}

class ReadState {
  ReadState({required this.userId, this.displayName = '', this.avatarUrl, this.lastReadId = 0});

  factory ReadState.fromJson(Json j) => ReadState(
        userId: asInt(j['user_id']),
        displayName: asStr(j['display_name']),
        avatarUrl: asStrOrNull(j['avatar_url']),
        lastReadId: asInt(j['last_read_id']),
      );

  final int userId;
  final String displayName;
  final String? avatarUrl;
  int lastReadId;

  User get user => User(id: userId, username: '', displayName: displayName, avatarUrl: avatarUrl);
}

/// Integrante de un grupo con su rol.
class GroupMember {
  GroupMember({required this.user, this.role = 'member', this.isMe = false, this.hasKey = false, this.available = true, this.joinedAt});

  factory GroupMember.fromJson(Json j) => GroupMember(
        user: User.fromJson(j),
        role: asStr(j['role'], 'member'),
        isMe: asBool(j['is_me']),
        hasKey: asBool(j['has_key']),
        available: j['available'] == null ? true : asBool(j['available']),
        joinedAt: asDate(j['joined_at']),
      );

  final User user;
  String role;
  final bool isMe;
  final bool hasKey;
  final bool available;
  final DateTime? joinedAt;

  bool get isManager => role == 'owner' || role == 'admin';
  String get roleLabel => groupRoleLabel(role);
}

String groupRoleLabel(String role) => switch (role) {
      'owner' => tr('Creador'),
      'admin' => tr('Administrador'),
      'moderator' => tr('Moderador'),
      _ => '',
    };

/// Opciones del chat que da el servidor: fondos, duraciones de los mensajes temporales y reacciones rápidas.
class ChatOptions {
  ChatOptions({
    this.wallpapers = const [],
    this.disappear = const [],
    this.reactions = defaultQuickReactions,
    this.defaultReactions = defaultQuickReactions,
    this.maxQuickReactions = 6,
    this.maxPins = 3,
    this.maxForward = 5,
    this.nicknameMax = 40,
    this.themes = const [],
    this.viewSeconds = const [0, 3, 5, 10],
  });

  static const defaultQuickReactions = ['❤️', '😂', '😮', '😢', '😡', '👍'];

  static List<String> _emojis(Object? v) => v is List ? v.map((e) => asStr(e)).where((e) => e.isNotEmpty).toList() : const [];

  factory ChatOptions.fromJson(Json j) {
    final defaults = _emojis(j['default_reactions']);
    final mine = _emojis(j['reactions']);
    return ChatOptions(
      themes: asList(j['themes'], (e) => MapEntry(asStr(e['key']), asStr(e['label']))),
      viewSeconds: j['view_seconds'] is List ? (j['view_seconds'] as List).map((e) => asInt(e)).toList() : const [0, 3, 5, 10],
      wallpapers: asList(j['wallpapers'], (e) => MapEntry(asStr(e['key']), asStr(e['label']))),
      disappear: asList(j['disappear_options'], (e) => MapEntry(asInt(e['seconds']), asStr(e['label']))),
      reactions: mine.isNotEmpty ? mine : (defaults.isNotEmpty ? defaults : defaultQuickReactions),
      defaultReactions: defaults.isNotEmpty ? defaults : defaultQuickReactions,
      maxQuickReactions: asInt(j['max_quick_reactions'], 6),
      maxPins: asInt(j['max_pins'], 3),
      maxForward: asInt(j['max_forward'], 5),
      nicknameMax: asInt(j['nickname_max'], 40),
    );
  }

  final List<MapEntry<String, String>> wallpapers;
  final List<MapEntry<int, String>> disappear;

  /// Reacciones rápidas propias (PUT me/chat-reactions); la primera es la del doble toque (❤️ por defecto).
  List<String> reactions;
  final List<String> defaultReactions;
  final int maxQuickReactions;
  final int maxPins;
  final int maxForward;
  final int nicknameMax;
  final List<MapEntry<String, String>> themes;
  final List<int> viewSeconds;
}

/// Texto cifrado de un mensaje y la época de la clave con la que se cifró.
class MessageCipher {
  MessageCipher(this.epoch, this.ciphertext);

  static MessageCipher? maybe(Object? v) {
    if (v is! Map) return null;
    final j = asMap(v);
    final text = asStr(j['ciphertext']);
    return text.isEmpty ? null : MessageCipher(asInt(j['epoch']), text);
  }

  final int epoch;
  final String ciphertext;
}

/// Archivo que no es público (cifrado o de visualización única): se descarga con el token.
class MessageFile {
  MessageFile({required this.url, this.size = 0, this.encrypted = false, this.mime, this.duration});

  static MessageFile? maybe(Object? v) {
    if (v is! Map) return null;
    final j = asMap(v);
    return MessageFile(
      url: asStr(j['url']),
      size: asInt(j['size']),
      encrypted: asBool(j['encrypted']),
      mime: asStrOrNull(j['mime']),
      duration: asIntOrNull(j['duration']),
    );
  }

  final String url;
  final int size;
  final bool encrypted;
  final String? mime;
  final int? duration;
}

/// Video público de un chat sin cifrar (los de visualización única y los cifrados llegan como [MessageFile]).
class MessageVideo {
  MessageVideo({required this.url, this.mime, this.duration = 0, this.width, this.height, this.posterUrl});

  static MessageVideo? maybe(Object? v) {
    if (v is! Map) return null;
    final j = asMap(v);
    return MessageVideo(
      url: asStr(j['url']),
      mime: asStrOrNull(j['mime']),
      duration: asInt(j['duration']),
      width: asIntOrNull(j['width']),
      height: asIntOrNull(j['height']),
      posterUrl: asStrOrNull(j['poster_url']),
    );
  }

  final String url;
  final String? mime;
  final int duration;
  final int? width;
  final int? height;
  final String? posterUrl;

  double get aspect => (width ?? 0) > 0 && (height ?? 0) > 0 ? width! / height! : 9 / 16;
}

/// Foto o video de visualización única: [seconds] null = hasta cerrarla. [opened]: lo abrieron todos.
class ViewOnce {
  ViewOnce({this.seconds, this.viewed = false, this.views = 0, this.opened = false});

  static ViewOnce? maybe(Object? v) {
    if (v is! Map) return null;
    final j = asMap(v);
    return ViewOnce(seconds: asIntOrNull(j['seconds']), viewed: asBool(j['viewed']), views: asInt(j['views']), opened: asBool(j['opened']));
  }

  final int? seconds;
  bool viewed;
  int views;
  bool opened;

  String get label => seconds == null || seconds == 0 ? tr('1 vez') : '${seconds}s';
}

class MessageReply {
  MessageReply({required this.id, this.senderId, this.senderName = '', this.isMine = false, this.text = '', this.available = true, this.cipher});

  factory MessageReply.fromJson(Json j) => MessageReply(
        id: asInt(j['id']),
        senderId: asIntOrNull(j['sender_id']),
        senderName: asStr(j['sender_name']),
        isMine: asBool(j['is_mine']),
        text: asStr(j['text']),
        available: asBool(j['available']),
        cipher: MessageCipher.maybe(j['e2ee']),
      );

  final int id;
  final int? senderId;
  final String senderName;
  final bool isMine;

  /// Con [cipher], la app pone aquí el resumen descifrado.
  String text;
  final bool available;
  final MessageCipher? cipher;
}

class MessageLocation {
  MessageLocation({required this.lat, required this.lng, this.name});

  static MessageLocation? maybe(Object? v) {
    if (v is! Map) return null;
    final j = asMap(v);
    return MessageLocation(lat: asDouble(j['lat']), lng: asDouble(j['lng']), name: asStrOrNull(j['name']));
  }

  final double lat;
  final double lng;
  final String? name;
}

class Reaction {
  Reaction(this.emoji, this.count);

  final String emoji;
  final int count;
}

class StoryRef {
  StoryRef({required this.id, this.expired = false, this.type, this.mediaUrl, this.body = '', this.background});

  factory StoryRef.fromJson(Json j) => StoryRef(
        id: asInt(j['id']),
        expired: asBool(j['expired']),
        type: asStrOrNull(j['type']),
        mediaUrl: asStrOrNull(j['media_url']),
        body: asStr(j['body']),
        background: asStrOrNull(j['background']),
      );

  final int id;
  final bool expired;
  final String? type;
  final String? mediaUrl;
  final String body;
  final String? background;
}

/// Publicación o reel compartido en un chat. En los chats cifrados viaja dentro del mensaje («p» del payload) con
/// la misma forma que devuelve el servidor en los chats sin cifrar (shared_post).
class SharedPostRef {
  SharedPostRef({
    required this.id,
    this.available = true,
    this.format = 'post',
    this.isReel = false,
    this.user,
    this.body = '',
    this.background,
    this.thumbUrl,
    this.mediaCount = 0,
    this.isAdult = false,
  });

  factory SharedPostRef.fromJson(Json j) => SharedPostRef(
        id: asInt(j['id']),
        available: j['available'] == null || asBool(j['available']),
        format: asStr(j['format'], 'post'),
        isReel: asBool(j['is_reel']),
        user: j['user'] is Map ? User.fromJson(asMap(j['user'])) : null,
        body: asStr(j['body']),
        background: asStrOrNull(j['background']),
        thumbUrl: asStrOrNull(j['thumb_url']),
        mediaCount: asInt(j['media_count']),
        isAdult: asBool(j['is_adult']),
      );

  /// La publicación original cuando se comparte un «compartido».
  factory SharedPostRef.ofPost(Post post) {
    final p = post.shared ?? post;
    final first = p.media.isEmpty ? null : p.media.first;
    final body = p.body.trim();
    return SharedPostRef(
      id: p.id,
      format: p.format,
      isReel: first?.isVideo ?? false,
      user: p.user,
      body: body.length > 160 ? '${body.substring(0, 159)}…' : body,
      background: p.background,
      thumbUrl: first == null ? null : (first.isVideo ? first.posterUrl : first.url),
      mediaCount: p.media.length,
      isAdult: p.isAdult,
    );
  }

  final int id;
  final bool available;
  final String format;
  final bool isReel;
  final User? user;
  final String body;
  final String? background;
  final String? thumbUrl;
  final int mediaCount;
  final bool isAdult;

  bool get isThread => format == 'thread';

  Json toJson() => {
        'id': id,
        'format': format,
        'is_reel': isReel,
        if (user != null)
          'user': {'id': user!.id, 'username': user!.username, 'display_name': user!.displayName, 'avatar_url': user!.avatarUrl, 'is_verified': user!.isVerified},
        'body': body,
        if (background != null) 'background': background,
        if (thumbUrl != null) 'thumb_url': thumbUrl,
        'media_count': mediaCount,
        'is_adult': isAdult,
      };
}

class Message {
  Message({
    required this.id,
    required this.conversationId,
    this.senderId,
    this.isMine = false,
    this.body,
    this.imageUrl,
    this.imageWidth,
    this.imageHeight,
    this.video,
    this.voice,
    this.gif,
    this.song,
    this.deleted = false,
    this.story,
    this.createdAt,
    this.kind = 'message',
    this.systemText,
    this.systemCode,
    this.reply,
    this.forwarded = false,
    this.location,
    this.pinned = false,
    this.reactions = const [],
    this.myReaction,
    this.expiresAt,
    this.context,
    this.noteText,
    this.sender,
    this.cipher,
    this.file,
    this.viewOnce,
    this.mediaCleared = false,
    this.gift,
    this.giftPrice,
    this.sharedPost,
    this.poll,
    this.editedAt,
    this.raw,
  });

  factory Message.fromJson(Json j) {
    final giftMap = asMapOrNull(j['gift']);
    final message = Message(
        raw: j,
        gift: _giftOf(giftMap),
        giftPrice: Money.maybe(giftMap?['price']),
        sharedPost: j['shared_post'] is Map ? SharedPostRef.fromJson(asMap(j['shared_post'])) : null,
        poll: ChatPoll.maybe(j['poll']),
        sender: j['sender'] is Map ? User.fromJson(asMap(j['sender'])) : null,
        cipher: MessageCipher.maybe(j['e2ee']),
        file: MessageFile.maybe(j['file']),
        viewOnce: ViewOnce.maybe(j['view_once']),
        mediaCleared: asBool(j['media_cleared']),
        id: asInt(j['id']),
        conversationId: asInt(j['conversation_id']),
        senderId: asIntOrNull(j['sender_id']),
        isMine: asBool(j['is_mine']),
        body: asStrOrNull(j['body']),
        imageUrl: asStrOrNull(j['image_url']),
        imageWidth: asIntOrNull(j['image_width']),
        imageHeight: asIntOrNull(j['image_height']),
        video: MessageVideo.maybe(j['video']),
        voice: VoiceNote.maybe(j['voice']),
        gif: Gif.maybe(j['gif']),
        song: j['song'] is Map ? Song.fromJson(asMap(j['song'])) : null,
        deleted: asBool(j['deleted']),
        story: j['story'] is Map ? StoryRef.fromJson(asMap(j['story'])) : null,
        createdAt: asDate(j['created_at']),
        kind: asStrOrNull(j['kind']) ?? 'message',
        systemText: asStrOrNull(j['system_text']),
        systemCode: asStrOrNull(j['system_code']),
        reply: j['reply_to'] is Map ? MessageReply.fromJson(asMap(j['reply_to'])) : null,
        forwarded: asBool(j['forwarded']),
        location: MessageLocation.maybe(j['location']),
        pinned: asBool(j['pinned']),
        reactions: asList(j['reactions'], (e) => Reaction(asStr(e['emoji']), asInt(e['count'], 1))),
        myReaction: asStrOrNull(j['my_reaction']),
        expiresAt: asDate(j['expires_at']),
        context: asStrOrNull(j['context']),
        noteText: asStrOrNull(j['note_text']),
        editedAt: asDate(j['edited_at']),
      );
    final opened = j['e2ee'] is Map ? asMap(j['e2ee'])['opened'] : null;
    if (opened is Map) {
      message.payload = E2eePayload(asMap(opened));
    }
    return message;
  }

  /// JSON del servidor tal como llegó (para guardar el chat en el teléfono).
  Json? raw;

  final int id;
  final int conversationId;
  final int? senderId;
  final bool isMine;
  String? body;
  String? imageUrl;
  int? imageWidth;
  int? imageHeight;
  MessageVideo? video;
  VoiceNote? voice;
  Gif? gif;

  /// Solo en mensajes antiguos: los chats ya no envían música.
  Song? song;
  bool deleted;
  final StoryRef? story;
  final DateTime? createdAt;

  /// «system»: aviso dentro del chat (p. ej. mensajes temporales activados), con su texto en [systemText].
  final String kind;
  final String? systemText;
  final String? systemCode;
  final MessageReply? reply;
  final bool forwarded;
  MessageLocation? location;
  bool pinned;
  List<Reaction> reactions;
  String? myReaction;

  /// Mensajes temporales: cuándo desaparece.
  final DateTime? expiresAt;

  /// «story_reaction» (reacción a la historia [story], con el emoji en [body]) o «note_reply» (respuesta a la
  /// nota cuyo texto es [noteText]).
  final String? context;
  final String? noteText;

  /// Quien lo envió (nombre y foto en los grupos).
  final User? sender;

  /// Cifrado de extremo a extremo: la app lo descifra en [payload] (null si no tiene la clave de esa época).
  MessageCipher? cipher;
  E2eePayload? payload;
  bool undecryptable = false;
  MessageFile? file;
  ViewOnce? viewOnce;

  /// Quien lo envió borró el archivo para liberar espacio.
  bool mediaCleared;

  /// Regalo enviado en el chat (context «gift»): imagen, nombre y costo.
  Gif? gift;
  Money? giftPrice;

  /// Publicación o reel compartido (en los cifrados se toma del payload).
  SharedPostRef? sharedPost;

  /// Encuesta del chat (pregunta + opciones con votos).
  ChatPoll? poll;
  DateTime? editedAt;

  bool get isEdited => editedAt != null;

  SharedPostRef? get sharedCard => sharedPost ?? payload?.sharedPost;

  static Gif? _giftOf(Json? g) => g == null || asStr(g['media_url']).isEmpty
      ? null
      : Gif(id: '', kind: asStr(g['kind'], 'sticker'), url: asStr(g['media_url']), width: asInt(g['width']), height: asInt(g['height']), title: asStr(g['name']));

  bool get isSystem => kind == 'system';

  /// Aviso de una acción del grupo que los administradores pueden ocultar.
  bool get isGroupAction {
    final code = systemCode;
    return isSystem &&
        code != null &&
        (code.startsWith('group:') || code.startsWith('disappear:') || const {'theme', 'wallpaper', 'bubble_style'}.contains(code));
  }
  bool get isStoryReaction => context == 'story_reaction';
  bool get expired => expiresAt != null && DateTime.now().isAfter(expiresAt!);
  bool get encrypted => cipher != null;

  /// El adjunto protegido (visualización única o cifrado) es un video.
  bool get fileIsVideo {
    final mime = file?.encrypted == true ? payload?.mime : file?.mime;
    return (mime ?? '').startsWith('video/') || payload?.type == 'video';
  }

  /// El adjunto protegido es una nota de voz (las de una sola vez).
  bool get fileIsAudio {
    final mime = file?.encrypted == true ? payload?.mime : file?.mime;
    return (mime ?? '').startsWith('audio/') || payload?.type == 'voice';
  }

  /// Envío optimista: se muestra al instante mientras el servidor lo confirma ([failed] si no se pudo enviar).
  bool pending = false;
  bool failed = false;

  /// Archivo local (foto/video/voz) mientras sube o desde la caché del dispositivo.
  String? localPath;

  /// Miniatura local del video pendiente.
  String? localPosterPath;

  /// Progreso de subida 0–1; null si no hay subida en curso.
  double? uploadProgress;

  /// Texto visible: el descifrado en los cifrados.
  String get text => cipher != null ? (payload?.body ?? '') : (body ?? '');

  /// Texto corto para respuestas y vistas previas.
  String get summary {
    if (deleted) return tr('Mensaje eliminado');
    if (viewOnce != null) {
      final seconds = viewOnce!.seconds;
      if (fileIsAudio) return tr('🎙️ Nota de voz de una vez');
      if (fileIsVideo) return seconds == null ? tr('🎥 Video de una vez') : tr('🎥 Video de {seconds} s', {'seconds': seconds});
      return seconds == null ? tr('📷 Foto de una vez') : tr('📷 Foto de {seconds} s', {'seconds': seconds});
    }
    if (cipher != null) {
      final p = payload;
      if (p == null) return '🔒 ${tr('Mensaje cifrado')}';
      return p.summary.replaceAll(RegExp(r'\s+'), ' ');
    }
    if (isStoryReaction) return tr('Reaccionó a una historia: {emoji}', {'emoji': body ?? ''});
    if (poll != null) return '📊 ${poll!.question}';
    if ((body ?? '').isNotEmpty) return body!.replaceAll(RegExp(r'\s+'), ' ');
    if (sharedPost != null) return tr('Publicación compartida');
    if (location != null) return tr('Ubicación');
    if (voice != null) return tr('Nota de voz');
    if (video != null) return tr('Video');
    if (imageUrl != null) return tr('Foto');
    if (context == 'pet_emote') {
      final t = gif?.title ?? '';
      return t.isNotEmpty ? '🐾 $t' : tr('Emote de mascota');
    }
    if (gif != null) return gif!.isSticker ? 'Sticker' : 'GIF';
    return tr('Canción');
  }

  /// Copia los cambios que llegan del sondeo (reacciones, fijado o eliminado).
  /// Video que se puede reproducir en el chat.
  bool get hasVideo => !deleted && !isSystem && viewOnce == null && !mediaCleared && (video != null || (payload?.type == 'video' && file != null));

  /// El contenido guardado cambió desde [other] (por ejemplo, un video editado).
  bool sameContent(Message other) =>
      cipher?.ciphertext == other.cipher?.ciphertext && video?.url == other.video?.url && editedAt == other.editedAt;

  /// Nombre del archivo en la caché del teléfono; cambia con cada edición.
  String get mediaKey => editedAt == null ? '$id' : '${id}_${editedAt!.millisecondsSinceEpoch ~/ 1000}';

  void updateFrom(Message other) {
    final edited = !other.deleted &&
        other.editedAt != null &&
        (other.editedAt != editedAt || other.cipher?.ciphertext != cipher?.ciphertext || other.video?.url != video?.url);
    if ((other.body ?? '') != (body ?? '')) body = other.body;
    if (other.editedAt != null) editedAt = other.editedAt;
    if (edited) {
      raw = other.raw ?? raw;
      cipher = other.cipher;
      payload = other.payload;
      undecryptable = false;
      file = other.file;
      video = other.video;
      localPath = other.localPath;
      localPosterPath = other.localPosterPath;
    }
    reactions = other.reactions;
    myReaction = other.myReaction;
    pinned = other.pinned;
    if (other.poll != null) poll = other.poll;
    if (other.viewOnce != null) viewOnce = other.viewOnce;
    mediaCleared = other.mediaCleared;
    if (other.mediaCleared || (other.file == null && file != null)) file = other.file;
    if (other.deleted && !deleted) markDeleted();
  }

  void markDeleted() {
    deleted = true;
    body = null;
    poll = null;
    cipher = null;
    payload = null;
    file = null;
    viewOnce = null;
    imageUrl = null;
    video = null;
    voice = null;
    gif = null;
    gift = null;
    song = null;
    location = null;
    pinned = false;
    reactions = const [];
    myReaction = null;
  }
}

/// Capa de una historia con foto o video. x/y es el centro en fracciones del lienzo; scale y rotation (radianes).
class StoryLayer {
  StoryLayer({
    required this.type,
    this.x = .5,
    this.y = .5,
    this.scale = 1,
    this.rotation = 0,
    this.text = '',
    this.color = '#FFFFFF',
    this.style = 'plain',
    this.font = 'display',
    this.animation = 'none',
    this.gifId,
    this.url,
    this.width = 0,
    this.height = 0,
    this.name = '',
    this.question = '',
    this.options = const [],
    this.username = '',
    this.label = '',
  });

  factory StoryLayer.fromJson(Json j) => StoryLayer(
        type: asStr(j['type']),
        x: asDouble(j['x'], .5),
        y: asDouble(j['y'], .5),
        scale: asDouble(j['scale'], 1),
        rotation: asDouble(j['rotation']),
        text: asStr(j['text']),
        color: asStr(j['color'], '#FFFFFF'),
        style: asStr(j['style'], 'plain'),
        font: asStr(j['font'], 'display'),
        animation: asStr(j['animation'], 'none'),
        gifId: asStrOrNull(j['gif_id']),
        url: asStrOrNull(j['url']),
        width: asInt(j['width']),
        height: asInt(j['height']),
        name: asStr(j['name']),
        question: asStr(j['question']),
        options: j['options'] is List ? (j['options'] as List).map((o) => '$o').toList() : const [],
        username: asStr(j['username']),
        label: asStr(j['label']),
      );

  /// Límites de tamaño que acepta el servidor (StoryOverlays).
  static const minScale = .3;
  static const maxScale = 4.0;

  final String type;
  double x;
  double y;
  double scale;
  double rotation;
  String text;
  String color;

  /// Efecto del texto (storyTextEffects) y fuente (storyFonts).
  String style;
  String font;
  String animation;
  final String? gifId;
  final String? url;
  final int width;
  final int height;
  String name;
  String question;
  List<String> options;
  String username;
  String label;

  /// Lo que se envía al publicar (el servidor vuelve a validarlo todo).
  Json toJson() => {
        'type': type,
        'x': double.parse(x.toStringAsFixed(4)),
        'y': double.parse(y.toStringAsFixed(4)),
        'scale': double.parse(scale.clamp(minScale, maxScale).toStringAsFixed(3)),
        'rotation': double.parse(math.atan2(math.sin(rotation), math.cos(rotation)).toStringAsFixed(4)),
        if (type == 'text') ...{
          'text': text,
          'color': color,
          'style': style,
          'font': font,
          if (animation != 'none') 'animation': animation,
        },
        if (type == 'sticker') 'gif_id': gifId,
        if (type == 'location') 'name': name,
        if (type == 'poll') ...{'question': question, 'options': options},
        if (type == 'mention') 'username': username,
        if (type == 'link') ...{'url': url, 'label': label},
      };

  /// Para un borrador: además, lo que hace falta para volver a dibujar el sticker sin pedirlo.
  Json toDraftJson() => {...toJson(), if (type == 'sticker') ...{'url': url, 'width': width, 'height': height}};
}

/// Resultados de la encuesta: counts solo llega después de votar (o en las historias propias).
class StoryPoll {
  StoryPoll({this.counts, this.total = 0, this.viewerChoice});

  static StoryPoll? maybe(dynamic v) => v is Map
      ? StoryPoll(
          counts: v['counts'] is List ? (v['counts'] as List).map((c) => asInt(c)).toList() : null,
          total: asInt(v['total']),
          viewerChoice: asIntOrNull(v['viewer_choice']),
        )
      : null;

  List<int>? counts;
  int total;
  int? viewerChoice;
}

class StoryItem {
  StoryItem({
    required this.id,
    required this.type,
    this.mediaUrl,
    this.mime,
    this.body = '',
    this.background,
    this.layers = const [],
    this.filter,
    this.live = false,
    this.poll,
    this.song,
    this.seconds = 6,
    this.views,
    this.reactions,
    this.myReaction,
    this.seen = false,
    this.createdAt,
    this.private = false,
    this.expired = false,
  });

  factory StoryItem.fromJson(Json j) => StoryItem(
        id: asInt(j['id']),
        type: asStr(j['type'], 'image'),
        mediaUrl: asStrOrNull(j['media_url']),
        mime: asStrOrNull(j['mime']),
        body: asStr(j['body']),
        background: asStrOrNull(j['background']),
        layers: asList(j['overlays'], StoryLayer.fromJson),
        filter: asStrOrNull(j['filter']),
        live: asBool(j['live']),
        poll: StoryPoll.maybe(j['poll']),
        song: j['song'] is Map ? Song.fromJson(asMap(j['song'])) : null,
        seconds: asInt(j['seconds'], 6),
        views: asIntOrNull(j['views']),
        reactions: asIntOrNull(j['reactions']),
        myReaction: asStrOrNull(j['my_reaction']),
        seen: asBool(j['seen']),
        createdAt: asDate(j['created_at']),
        private: asBool(j['private']),
        expired: asBool(j['expired']),
      );

  final int id;
  final String type;
  final String? mediaUrl;

  /// Solo yo (solo llega en las propias): nadie más la ve y no se borra al vencer.
  bool private;

  /// Propia y «Solo yo» con más de 24 horas (solo se ve en Guardado › Solo yo).
  final bool expired;
  final String? mime;
  final String body;
  final String? background;
  final List<StoryLayer> layers;
  final String? filter;

  /// Foto en movimiento: su video corto se repite en bucle durante [seconds] con la etiqueta LIVE.
  final bool live;
  final StoryPoll? poll;
  final Song? song;
  final int seconds;
  int? views;

  /// Cuántas reacciones tiene (solo en las propias) y la de quien mira (en las ajenas).
  int? reactions;
  String? myReaction;
  bool seen;
  final DateTime? createdAt;

  bool get isVideo => type == 'video';
  bool get isText => type == 'text';
}

class StoryGroup {
  StoryGroup({required this.user, this.own = false, this.suggested = false, this.replyBlocked, this.note, required this.items});

  factory StoryGroup.fromJson(Json j) => StoryGroup(
        user: User.fromJson(asMap(j['user'])),
        own: asBool(j['own']),
        suggested: asBool(j['suggested']),
        replyBlocked: asStrOrNull(j['reply_blocked']),
        note: Note.maybe(j['note']),
        items: asList(j['items'], StoryItem.fromJson),
      );

  final User user;
  final bool own;

  /// Cuenta que no sigue, sugerida (va al final de la barra).
  final bool suggested;
  final String? replyBlocked;

  /// Nota de 6 horas de esa persona (si quien mira puede verla).
  Note? note;
  final List<StoryItem> items;

  bool get hasUnseen => items.any((i) => !i.seen);

  int get firstUnseen {
    final i = items.indexWhere((s) => !s.seen);
    return i < 0 ? 0 : i;
  }
}

/// Nota de 6 horas: texto corto, sticker y/o fragmento de canción que se muestra como una nube sobre el avatar.
/// [audience], [likes], [views] y [friendViews] solo llegan en la propia.
class Note {
  Note({
    required this.id,
    required this.user,
    this.own = false,
    required this.body,
    this.sticker,
    this.song,
    this.liked = false,
    this.likes,
    this.views,
    this.friendViews,
    this.audience,
    this.audienceLabel,
    this.createdAt,
    this.expiresAt,
  });

  factory Note.fromJson(Json j) => Note(
        id: asInt(j['id']),
        user: User.fromJson(asMap(j['user'])),
        own: asBool(j['own']),
        body: asStr(j['body']),
        sticker: Gif.maybe(j['sticker']),
        song: j['song'] is Map ? Song.fromJson(asMap(j['song'])) : null,
        liked: asBool(j['liked']),
        likes: asIntOrNull(j['likes']),
        views: asIntOrNull(j['views']),
        friendViews: asIntOrNull(j['friend_views']),
        audience: asStrOrNull(j['audience']),
        audienceLabel: asStrOrNull(j['audience_label']),
        createdAt: asDate(j['created_at']),
        expiresAt: asDate(j['expires_at']),
      );

  static Note? maybe(dynamic v) => v is Map ? Note.fromJson(asMap(v)) : null;

  final int id;
  final User user;
  final bool own;
  final String body;
  final Gif? sticker;
  final Song? song;
  bool liked;
  final int? likes;
  final int? views;
  final int? friendViews;
  final String? audience;
  final String? audienceLabel;
  final DateTime? createdAt;
  final DateTime? expiresAt;

  bool get expired => expiresAt != null && DateTime.now().isAfter(expiresAt!);

  /// Texto corto para la nube: el de la nota o, si no tiene, la canción.
  String get label {
    if (body.isNotEmpty) return body;
    final s = song;
    if (s != null && s.available) return '♪ ${s.title}';
    return '';
  }
}

class CommunityAccess {
  CommunityAccess({
    this.member = false,
    this.owner = false,
    this.manager = false,
    this.banned = false,
    this.pending = false,
    this.canView = false,
    this.canPost = false,
  });

  factory CommunityAccess.fromJson(Json j) => CommunityAccess(
        member: asBool(j['member']),
        owner: asBool(j['owner']),
        manager: asBool(j['manager']),
        banned: asBool(j['banned']),
        pending: asBool(j['pending']),
        canView: asBool(j['can_view']),
        canPost: asBool(j['can_post']),
      );

  final bool member;
  final bool owner;
  final bool manager;
  final bool banned;
  final bool pending;
  final bool canView;
  final bool canPost;
}

class Community {
  Community({
    required this.id,
    required this.slug,
    required this.name,
    this.description = '',
    this.category = '',
    this.avatarUrl,
    this.coverUrl,
    this.visibility = 'public',
    this.membersCount = 0,
    this.postsCount = 0,
    this.isVerified = false,
    this.createdAt,
    this.role,
    this.status,
    this.ownerUsername,
    this.ownerName,
    this.access,
    this.pendingRequests = 0,
    this.webUrl = '',
    this.kind = 'club',
    this.locationCity,
    this.locationRegion,
  });

  factory Community.fromJson(Json j) {
    final membership = asMapOrNull(j['membership']);
    final owner = asMapOrNull(j['owner']);
    return Community(
      id: asInt(j['id']),
      slug: asStr(j['slug']),
      name: asStr(j['name']),
      description: asStr(j['description']),
      category: asStr(j['category']),
      kind: asStr(j['kind'], 'club'),
      locationCity: asStrOrNull(j['location_city']),
      locationRegion: asStrOrNull(j['location_region']),
      avatarUrl: asStrOrNull(j['avatar_url']),
      coverUrl: asStrOrNull(j['cover_url']),
      visibility: asStr(j['visibility'], 'public'),
      membersCount: asInt(j['members_count']),
      postsCount: asInt(j['posts_count']),
      isVerified: asBool(j['is_verified']),
      createdAt: asDate(j['created_at']),
      role: membership == null ? null : asStrOrNull(membership['role']),
      status: membership == null ? null : asStrOrNull(membership['status']),
      ownerUsername: owner == null ? null : asStrOrNull(owner['username']),
      ownerName: owner == null ? null : asStrOrNull(owner['display_name']),
      access: j['access'] is Map ? CommunityAccess.fromJson(asMap(j['access'])) : null,
      pendingRequests: asInt(j['pending_requests']),
      webUrl: asStr(j['web_url']),
    );
  }

  final int id;
  final String slug;
  final String name;
  final String description;
  final String category;
  final String? avatarUrl;
  final String? coverUrl;
  final String visibility;
  final int membersCount;
  final int postsCount;
  final bool isVerified;
  final DateTime? createdAt;
  final String? role;
  final String? status;
  final String? ownerUsername;
  final String? ownerName;
  final CommunityAccess? access;
  final int pendingRequests;
  final String webUrl;
  final String kind;
  final String? locationCity;
  final String? locationRegion;

  bool get isPrivate => visibility == 'private';
  bool get isMember => status == 'active';
  bool get isSales => kind == 'sales';
  bool get isClub => kind == 'club';
}

class Hashtag {
  Hashtag({required this.tag, this.category, this.postsCount = 0});

  factory Hashtag.fromJson(Json j) => Hashtag(tag: asStr(j['tag']), category: asStrOrNull(j['category']), postsCount: asInt(j['posts_count']));

  final String tag;
  final String? category;
  final int postsCount;
}

class Member {
  Member({required this.user, this.role = 'member', this.status = 'active'});

  factory Member.fromJson(Json j) => Member(user: User.fromJson(j), role: asStr(j['role'], 'member'), status: asStr(j['status'], 'active'));

  final User user;
  final String role;
  final String status;
}

class SessionItem {
  SessionItem({
    required this.id,
    required this.name,
    this.deviceType = 'other',
    this.current = false,
    this.lastUsedAt,
    this.lastIp,
    this.createdAt,
  });

  factory SessionItem.fromJson(Json j) => SessionItem(
        id: asInt(j['id']),
        name: asStr(j['name'], tr('Dispositivo')),
        deviceType: asStr(j['device_type'], 'other'),
        current: asBool(j['current']),
        lastUsedAt: asDate(j['last_used_at']),
        lastIp: asStrOrNull(j['last_ip']),
        createdAt: asDate(j['created_at']),
      );

  final int id;
  final String name;
  final String deviceType;
  final bool current;
  final DateTime? lastUsedAt;
  final String? lastIp;
  final DateTime? createdAt;
}
