-- Avisos de atención de mascota (cada ~6 h) y preferencia por usuario en el chat.

ALTER TABLE conversation_pet_users
    ADD COLUMN pet_attention_push TINYINT(1) NOT NULL DEFAULT 1
        COMMENT '1 = recibir avisos push cada 6h para cuidar la racha'
        AFTER pet_hidden;

CREATE TABLE IF NOT EXISTS pet_attention_push_sent (
    id               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    user_id          BIGINT UNSIGNED NOT NULL,
    conversation_id  BIGINT UNSIGNED NOT NULL,
    tip_key          VARCHAR(32) NOT NULL,
    sent_at          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    KEY idx_pet_attn_user_conv_time (user_id, conversation_id, sent_at),
    KEY idx_pet_attn_sent_at (sent_at),
    CONSTRAINT fk_pet_attn_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT fk_pet_attn_conv FOREIGN KEY (conversation_id) REFERENCES conversations (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
