import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../app.dart';
import '../screens/ads/ads_screen.dart';
import '../screens/birthday/birthday_letter_screen.dart';
import '../screens/explore/post_list_screens.dart';
import '../screens/notifications/follow_requests_screen.dart';
import '../screens/profile/profile_photo_viewer.dart';
import '../screens/settings/account_status_screen.dart';
import '../screens/settings/verification_screen.dart';
import '../screens/share/share_in_sheet.dart';
import '../screens/wallet/collaborator_screen.dart';
import '../screens/wallet/gifts_screen.dart';
import '../screens/wallet/wallet_screen.dart';
import '../screens/xmas/xmas_tree_screen.dart';
import 'events.dart';
import 'fcm.dart';
import 'i18n.dart';
import 'livekit_incoming.dart';
import 'livekit_nav.dart';
import 'nav.dart';
import 'routes.dart';
import 'session.dart';
import 'share_in.dart';

/// Enlaces que abren la app: trevix://open/post.php?id=5 y, con el dominio asociado, https://treviix.app/post.php?id=5.
/// Los avisos de Android abren también messages.php?c=ID (un chat) y notifications.php (la pestaña de notificaciones).
/// iOS los entrega como ruta (FlutterDeepLinkingEnabled); si la sesión aún no está lista quedan pendientes hasta el inicio.
class DeepLinks with WidgetsBindingObserver {
  DeepLinks._();

  static final DeepLinks instance = DeepLinks._();

  Uri? _pending;
  SharedContent? _pendingShare;
  bool _ready = false;
  String? _lastOpened;
  DateTime? _lastOpenedAt;

  /// Recibe un enlace directo desde Android/iOS (al tocar una notificación).
  void receive(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null) return;
    _pending = uri;
    _flush();
  }

  /// Se registra antes que la app para recibir el enlace primero (el Navigator no conoce estas rutas).
  void install() {
    WidgetsBinding.instance.addObserver(this);
    final initial = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    if (initial != '/' && initial.isNotEmpty) _pending = Uri.tryParse(initial);
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    _pending = routeInformation.uri;
    _flush();
    return true;
  }

  /// El inicio (con sesión) avisa que ya puede abrir pantallas.
  void attach() {
    _ready = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _flush();
      FcmPush.consumePendingLink();
    });
  }

  void detach() => _ready = false;

  /// Fotos, videos o texto compartidos desde otra app ([ShareIn]).
  void share(SharedContent content) {
    _pendingShare = content;
    _flush();
  }

  void _flush() {
    final context = navigatorKey.currentState?.overlay?.context;
    if (!_ready || context == null) return;
    final shared = _pendingShare;
    if (shared != null) {
      _pendingShare = null;
      openSharedContent(context, shared);
    }
    final uri = _pending;
    if (uri == null) return;
    _pending = null;
    final key = uri.toString();
    final now = DateTime.now();
    if (_lastOpened == key && _lastOpenedAt != null && now.difference(_lastOpenedAt!).inMilliseconds < 1500) {
      return;
    }
    _lastOpened = key;
    _lastOpenedAt = now;
    if (uri.scheme == 'file') {
      ShareIn.fromFileUri(uri).then((content) {
        if (content != null) share(content);
      });
      return;
    }
    open(context, uri);
  }

  /// Ruta de TREVIX que representa el enlace: «post.php», «profile.php»…
  static String page(Uri uri) {
    final segments = [
      if (uri.scheme == 'trevix' && uri.host.isNotEmpty && uri.host != 'open') uri.host,
      ...uri.pathSegments.where((s) => s.isNotEmpty),
    ];
    return segments.isEmpty ? '' : segments.last.toLowerCase();
  }

  /// Enlace relativo que entrega el servidor en un aviso («post.php?id=5»).
  static Uri? link(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.hasScheme && uri.scheme != 'trevix' && uri.scheme != 'https') return null;
    return page(uri).isEmpty ? null : uri;
  }

  /// Abre la pantalla que corresponde. Devuelve false si el enlace no lleva a ninguna (entonces solo se abre la app).
  static bool open(BuildContext context, Uri uri) {
    final q = uri.queryParameters;
    final id = int.tryParse(q['id'] ?? '') ?? 0;
    switch (page(uri)) {
      case 'post.php' when id > 0 && (int.tryParse(q['comment'] ?? '') ?? 0) > 0:
        openPost(context, id, commentId: int.parse(q['comment']!));
      case 'post.php' when id > 0:
        openPostOrReel(context, id);
      case 'birthday.php' when id > 0:
        push(context, BirthdayLetterScreen(id: id), fullscreen: true);
      case 'appeals.php':
        push(context, const AccountStatusScreen());
      case 'playlist.php' when id > 0:
        openPlaylistById(context, id);
      case 'profile.php' when (q['photo'] ?? '').isNotEmpty:
        _openOwnPhoto(context, q['photo']!);
      case 'profile.php' || 'artist.php' when (q['u'] ?? '').isNotEmpty:
        openProfile(context, q['u']!);
      case 'community.php' when (q['c'] ?? '').isNotEmpty:
        openCommunity(context, q['c']!, requests: q['tab'] == 'requests');
      case 'music.php' when id > 0:
        openSong(context, id);
      case 'explore.php' when (q['tag'] ?? '').isNotEmpty:
        openHashtag(context, q['tag']!);
      case 'explore.php' when q['type'] == 'featured':
        push(context, const FeaturedScreen());
      case 'event.php' when id > 0:
        openEvent(context, id);
      case 'events.php':
        push(context, const EventsScreen());
      case 'messages.php' when (int.tryParse(q['c'] ?? '') ?? 0) > 0:
        openChat(context, int.parse(q['c']!));
      case 'messages.php':
        Navigator.of(context).popUntil((r) => r.isFirst);
        homeTabRequest.value = 2;
      case 'g.php' when (q['c'] ?? '').isNotEmpty:
        openGroupInvite(context, q['c']!);
      case 'wallet.php' || 'wallet':
        push(context, switch (q['tab']) {
          'collaborator' => const CollaboratorScreen(),
          'subscriptions' => const SubscriptionsScreen(),
          'subscribers' => const SubscribersScreen(),
          _ => const WalletScreen(),
        });
      case 'ads.php':
        push(context, AdsScreen(mine: q['tab'] == 'mine' || uri.fragment.startsWith('anuncio-')));
      case 'xmas.php':
        final tree = int.tryParse(q['tree'] ?? '') ?? 0;
        openXmasTree(context, treeId: tree > 0 ? tree : null);
      case 'gifts.php':
        push(context, GiftsScreen(tab: const {'mine', 'received', 'sent'}.contains(q['tab']) ? q['tab']! : 'shop'));
      case 'stories.php' when (q['u'] ?? '').isNotEmpty:
        openUserStories(context, q['u']!);
      case 'livekit-call.php' when id > 0:
        if (q['answer'] == '1') {
          LiveKitIncoming.instance.requestAnswer(id);
        } else {
          LiveKitIncoming.instance.hint(id);
        }
      case 'livekit-live.php' when id > 0:
        openLiveSession(context, id, hostUsername: q['u']).catchError((e) {
          if (context.mounted) toastError(context, e);
        });
      case 'notifications.php' when q['tab'] == 'verification':
        push(context, const VerificationScreen());
      case 'notifications.php':
        Navigator.of(context).popUntil((r) => r.isFirst);
        homeTabRequest.value = 3;
        if (q['tab'] == 'requests') push(context, const FollowRequestsScreen());
      default:
        return false;
    }
    return true;
  }

  static void _openOwnPhoto(BuildContext context, String kindRaw) {
    final me = context.read<AppState>().me;
    if (me == null) return;
    final cover = kindRaw == 'cover';
    final pages = <ProfilePhotoPage>[];
    if (cover && (me.user.coverUrl ?? '').isNotEmpty) {
      pages.add(ProfilePhotoPage(kind: ProfilePhotoKind.cover, url: me.user.coverUrl!, label: tr('Foto de portada')));
    } else if ((me.user.avatarUrl ?? '').isNotEmpty) {
      pages.add(ProfilePhotoPage(kind: ProfilePhotoKind.avatar, url: me.user.avatarUrl!, label: tr('Foto de perfil')));
    }
    if (pages.isEmpty) return;
    openProfilePhotos(context, user: me.user, pages: pages, initialIndex: 0, isOwn: true);
  }
}
