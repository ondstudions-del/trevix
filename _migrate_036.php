<?php
declare(strict_types=1);

$token = 'cl036-' . hash('sha256', 'trevix-comment-like-notifications-036');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit('missing');
}

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;

header('Content-Type: text/plain; charset=utf-8');

try {
    $pdo = Database::connection();
    $row = $pdo->query("SHOW COLUMNS FROM notifications LIKE 'type'")->fetch();
    $type = (string) ($row['Type'] ?? '');
    if (str_contains($type, 'comment_like')) {
        @unlink(__FILE__);
        echo "OK: already has comment_like\n";
        exit;
    }
    $pdo->exec("ALTER TABLE notifications
        MODIFY type ENUM(
            'follow', 'follow_request', 'follow_accepted', 'like', 'comment_like', 'comment', 'reply', 'mention', 'share',
            'community', 'community_request', 'community_accepted', 'system',
            'song_approved', 'song_rejected', 'song_removed',
            'story_mention', 'event_going', 'featured',
            'warning', 'verification_approved', 'verification_rejected',
            'appeal_accepted', 'appeal_rejected',
            'subscription', 'topup_approved', 'topup_rejected', 'withdrawal_paid', 'withdrawal_rejected',
            'wallet_adjusted', 'collaborator_enabled',
            'gift', 'new_post', 'new_note', 'new_story',
            'ad_approved', 'ad_rejected', 'ad_finished'
        ) NOT NULL");
    @unlink(__FILE__);
    echo "OK: comment_like added\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
