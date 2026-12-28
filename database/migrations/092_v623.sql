-- TREVIX 6.0.23 · Invitaciones a comunidades, publicación anclada y ajustes de chat

CREATE TABLE IF NOT EXISTS community_invites (
    community_id  BIGINT UNSIGNED NOT NULL,
    user_id       BIGINT UNSIGNED NOT NULL,
    inviter_id    BIGINT UNSIGNED NOT NULL,
    created_at    DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (community_id, user_id),
    KEY idx_community_invites_user (user_id),
    KEY idx_community_invites_inviter (inviter_id, created_at),
    CONSTRAINT fk_community_invites_community FOREIGN KEY (community_id) REFERENCES communities (id) ON DELETE CASCADE,
    CONSTRAINT fk_community_invites_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT fk_community_invites_inviter FOREIGN KEY (inviter_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

ALTER TABLE users
    ADD COLUMN pinned_post_id BIGINT UNSIGNED NULL;

CREATE TABLE IF NOT EXISTS user_chat_settings (
    user_id          BIGINT UNSIGNED NOT NULL,
    block_spam       TINYINT(1)      NOT NULL DEFAULT 0,
    welcome_enabled  TINYINT(1)      NOT NULL DEFAULT 0,
    welcome_text     VARCHAR(300)    NOT NULL DEFAULT '',
    away_enabled     TINYINT(1)      NOT NULL DEFAULT 0,
    away_text        VARCHAR(300)    NOT NULL DEFAULT '',
    updated_at       DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id),
    CONSTRAINT fk_user_chat_settings_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

ALTER TABLE conversation_participants
    ADD COLUMN spam_state TINYINT(1) NOT NULL DEFAULT 0 COMMENT '0 sin evaluar, 1 spam, 2 no es spam',
    ADD COLUMN welcome_sent TINYINT(1) NOT NULL DEFAULT 0,
    ADD COLUMN away_sent_at DATETIME NULL;

ALTER TABLE messages
    MODIFY COLUMN context ENUM('story_reaction', 'note_reply', 'gift', 'gift_thanks', 'pet_emote', 'auto_reply') NULL;
