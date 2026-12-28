import 'package:flutter_test/flutter_test.dart';
import 'package:trevix/core/background.dart';
import 'package:trevix/core/deeplinks.dart';
import 'package:trevix/l10n/en.dart';
import 'package:trevix/l10n/pt.dart';
import 'package:trevix/models/models.dart';
import 'package:trevix/screens/notifications/notifications_screen.dart';

void main() {
  test('el modelo lee contenido, grupo, destino y acciones', () {
    final n = NotificationItem.fromJson({
      'id': 9,
      'type': 'friend_post',
      'actor': {'id': 2, 'display_name': 'Ana', 'username': 'ana'},
      'text': 'publicó un reel nuevo.',
      'post_id': 40,
      'content': 'reel',
      'group': 'content',
      'label': 'Nuevo video',
      'link': 'post.php?id=40',
      'actions': ['like', 'read'],
    });
    expect(n.isVideo, isTrue);
    expect(n.group, 'content');
    expect(n.label, 'Nuevo video');
    expect(n.link, 'post.php?id=40');
    expect(n.actions, ['like', 'read']);
    expect(n.canDismiss, isTrue);
    expect(n.canMute, isTrue);
    expect(n.isSystem, isFalse);
  });

  test('avisos de sistema, sugerencias y respuestas antiguas', () {
    final warn = NotificationItem.fromJson({'id': 1, 'type': 'content_hidden', 'group': 'system', 'link': 'appeals.php'});
    expect(warn.isSystem, isTrue);
    expect(warn.accountStatus, isTrue);
    expect(warn.canMute, isFalse);

    final community = NotificationItem.fromJson({
      'id': 2,
      'type': 'suggest_community',
      'group': 'suggestions',
      'community_id': 5,
      'entity': {'kind': 'community', 'id': 5, 'name': 'Música'},
      'actions': ['join', 'not_interested'],
    });
    expect(community.isSuggestion, isTrue);
    expect(community.isSystem, isFalse);
    expect(community.canDismiss, isTrue);
    expect(community.actions, contains('join'));

    final live = NotificationItem.fromJson({'id': 3, 'type': 'live_started', 'live_active': true, 'ref_id': 8});
    expect(live.isLive && live.liveActive, isTrue);

    final old = NotificationItem.fromJson({'id': 4, 'type': 'like'});
    expect(old.group, 'activity');
    expect(old.actions, isEmpty);
    expect(old.link, isEmpty);
  });

  test('los enlaces de los avisos se interpretan', () {
    final comment = DeepLinks.link('post.php?id=12&comment=34')!;
    expect(DeepLinks.page(comment), 'post.php');
    expect(comment.queryParameters['comment'], '34');
    final requests = DeepLinks.link('community.php?c=musica&tab=requests')!;
    expect(DeepLinks.page(requests), 'community.php');
    expect(requests.queryParameters['tab'], 'requests');
    expect(DeepLinks.page(DeepLinks.link('appeals.php')!), 'appeals.php');
    expect(DeepLinks.page(DeepLinks.link('trevix://open/wallet.php?tab=subscribers')!), 'wallet.php');
    expect(DeepLinks.link(''), isNull);
    expect(DeepLinks.link('file:///etc/passwd'), isNull);
  });

  test('los avisos de respaldo usan los mismos textos', () {
    expect(BackgroundNotices.describe({'type': 'live_started', 'live_active': false, 'text': 'estuvo en vivo.'}), isNull);
    expect(
      BackgroundNotices.describe({'type': 'follow', 'actor': {'display_name': 'Ana'}, 'text': 'empezó a seguirte.'}),
      ('Ana', 'Empezó a seguirte.'),
    );
    final system = BackgroundNotices.describe({'type': 'warning', 'label': 'Tu cuenta', 'text': 'te envió una advertencia.', 'excerpt': 'Spam'})!;
    expect(system.$1, 'Tu cuenta');
    expect(system.$2, contains('Spam'));
  });

  test('los filtros de la bandeja están traducidos', () {
    expect(notificationFilters.map((f) => f.$1), ['all', 'comments', 'follows', 'content', 'communities', 'suggestions', 'system']);
    for (final (_, label, _) in notificationFilters) {
      expect(en.containsKey(label), isTrue, reason: label);
      expect(pt.containsKey(label), isTrue, reason: label);
    }
  });
}
