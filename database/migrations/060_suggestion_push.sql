-- Avisos de sugerencias de amistad y comunidades (preferencia + control anti-spam).
ALTER TABLE users
    ADD COLUMN notify_suggestions TINYINT(1) NOT NULL DEFAULT 1 AFTER notify_mentions;

CREATE TABLE IF NOT EXISTS suggestion_push_sent (
    id         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    user_id    BIGINT UNSIGNED NOT NULL,
    kind       ENUM('friend', 'community') NOT NULL,
    ref_id     BIGINT UNSIGNED NOT NULL COMMENT 'users.id o communities.id',
    sent_at    DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_suggestion_push_user_time (user_id, sent_at),
    KEY idx_suggestion_push_user_kind_ref (user_id, kind, ref_id, sent_at),
    CONSTRAINT fk_suggestion_push_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

ALTER TABLE notifications
    MODIFY type ENUM(
        'follow', 'follow_request', 'follow_accepted', 'like', 'comment_like', 'comment', 'reply', 'mention', 'share',
        'community', 'community_request', 'community_accepted', 'system',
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
    ) NOT NULL;