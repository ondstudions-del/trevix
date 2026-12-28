-- TREVIX 6.0.27 · Notificaciones por categoría, metadatos y silencios persistentes

ALTER TABLE users
    ADD COLUMN notify_posts TINYINT(1) NOT NULL DEFAULT 1,
    ADD COLUMN notify_stories TINYINT(1) NOT NULL DEFAULT 1,
    ADD COLUMN notify_live TINYINT(1) NOT NULL DEFAULT 1,
    ADD COLUMN notify_communities TINYINT(1) NOT NULL DEFAULT 1,
    ADD COLUMN notify_followups TINYINT(1) NOT NULL DEFAULT 1;

UPDATE users SET notify_posts = notify_follows, notify_stories = notify_follows, notify_live = notify_follows, notify_communities = notify_follows;

ALTER TABLE notifications
    ADD COLUMN meta JSON NULL COMMENT 'Motivo, plazo o datos del aviso',
    ADD COLUMN push_done TINYINT(1) NOT NULL DEFAULT 0 COMMENT '1 = ya se entregó por push';

CREATE TABLE IF NOT EXISTS notification_mutes (
    user_id     BIGINT UNSIGNED NOT NULL,
    kind        VARCHAR(16)     NOT NULL COMMENT 'user, community, group, dismiss_user, dismiss_group, dismiss_comm',
    ref_id      BIGINT UNSIGNED NOT NULL,
    created_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, kind, ref_id),
    KEY idx_notification_mutes_ref (kind, ref_id),
    CONSTRAINT fk_notification_mutes_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

ALTER TABLE suggestion_push_sent
    MODIFY COLUMN kind VARCHAR(24) NOT NULL;
