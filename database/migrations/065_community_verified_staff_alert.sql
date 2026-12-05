ALTER TABLE communities
    ADD COLUMN is_verified TINYINT(1) NOT NULL DEFAULT 0 COMMENT 'Distintivo de comunidad verificada'
    AFTER posts_count;

ALTER TABLE notifications
    MODIFY type ENUM(
        'follow', 'follow_request', 'follow_accepted', 'like', 'comment_like', 'comment', 'reply', 'mention', 'share',
        'community', 'community_request', 'community_accepted', 'community_staff_alert', 'system',
        'song_approved', 'song_rejected', 'song_removed',
        'story_mention', 'event_going', 'featured',
        'warning', 'verification_approved', 'verification_rejected',
        'appeal_accepted', 'appeal_rejected',
        'subscription', 'topup_approved', 'topup_rejected', 'withdrawal_paid', 'withdrawal_rejected',
        'wallet_adjusted', 'collaborator_enabled',
        'gift', 'new_post', 'new_note', 'new_story',
        'ad_approved', 'ad_rejected', 'ad_finished',
        'suggest_user', 'suggest_community'
    ) NOT NULL;

CREATE TABLE IF NOT EXISTS community_staff_alerts (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    community_id  BIGINT UNSIGNED NOT NULL,
    message       VARCHAR(500)    NOT NULL,
    created_by    BIGINT UNSIGNED NOT NULL,
    created_at    DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_csa_community (community_id, created_at),
    CONSTRAINT fk_csa_community FOREIGN KEY (community_id) REFERENCES communities (id) ON DELETE CASCADE,
    CONSTRAINT fk_csa_staff FOREIGN KEY (created_by) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;