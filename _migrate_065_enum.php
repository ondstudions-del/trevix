<?php
declare(strict_types=1);

$token = 'cl065e-' . hash('sha256', 'trevix-community-staff-alert-enum');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');

use Trevix\Core\Database;

try {
    $pdo = Database::connection();
    $row = $pdo->query("SHOW COLUMNS FROM notifications LIKE 'type'")->fetch();
    $type = (string) ($row['Type'] ?? '');
    if (str_contains($type, 'community_staff_alert')) {
        @unlink(__FILE__);
        echo "OK: already has community_staff_alert\n";
        exit;
    }
    $pdo->exec("ALTER TABLE notifications
        MODIFY type ENUM(
            'follow', 'follow_request', 'follow_accepted', 'like', 'comment_like', 'comment', 'reply', 'mention', 'share',
            'community', 'community_request', 'community_accepted', 'community_staff_alert', 'system',
            'song_approved', 'song_rejected', 'song_removed',
            'story_mention', 'story_reaction', 'event_going', 'featured',
            'warning', 'verification_approved', 'verification_rejected',
            'appeal_accepted', 'appeal_rejected',
            'subscription', 'topup_approved', 'topup_rejected', 'withdrawal_paid', 'withdrawal_rejected',
            'wallet_adjusted', 'collaborator_enabled',
            'gift', 'new_post', 'new_note', 'new_story', 'note_like',
            'profile_photo_like', 'profile_photo_comment',
            'ad_approved', 'ad_rejected', 'ad_finished',
            'oauth_app_approved', 'oauth_app_rejected',
            'suggest_user', 'suggest_community'
        ) NOT NULL");
    @unlink(__FILE__);
    echo "OK: community_staff_alert added\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}