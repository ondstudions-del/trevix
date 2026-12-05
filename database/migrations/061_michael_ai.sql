-- TREVIX · Cuenta conversacional automatizada (panel MICHAEL AI).
-- Solo para bases creadas antes de este cambio; trevix_db.sql ya lo incluye.

ALTER TABLE messages
    ADD COLUMN sent_by_michael TINYINT(1) NOT NULL DEFAULT 0
        COMMENT 'Respuesta automática de la cuenta conversacional vinculada'
        AFTER sent_by_ix;

CREATE TABLE IF NOT EXISTS michael_memory (
    user_id         BIGINT UNSIGNED NOT NULL,
    nickname        VARCHAR(80)     NULL,
    preferences     TEXT            NULL COMMENT 'Hechos y gustos compartidos voluntariamente (texto plano)',
    summary         TEXT            NULL COMMENT 'Resumen conversacional para continuidad',
    message_count   INT UNSIGNED    NOT NULL DEFAULT 0,
    first_at        DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_at         DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id),
    CONSTRAINT fk_michael_memory_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS michael_chat_state (
    conversation_id   BIGINT UNSIGNED NOT NULL,
    peer_user_id      BIGINT UNSIGNED NOT NULL,
    manual_pause      TINYINT(1)      NOT NULL DEFAULT 0 COMMENT 'Admin pausó la automatización de este chat',
    auto_paused_until DATETIME        NULL COMMENT 'Pausa tras respuesta manual del equipo',
    inbound_count     INT UNSIGNED    NOT NULL DEFAULT 0,
    outbound_count    INT UNSIGNED    NOT NULL DEFAULT 0,
    last_inbound_at   DATETIME        NULL,
    last_outbound_at  DATETIME        NULL,
    last_error        VARCHAR(500)    NULL,
    created_at        DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at        DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (conversation_id),
    KEY idx_michael_chat_peer (peer_user_id, updated_at),
    KEY idx_michael_chat_pause (manual_pause, auto_paused_until),
    CONSTRAINT fk_michael_chat_conversation FOREIGN KEY (conversation_id) REFERENCES conversations (id) ON DELETE CASCADE,
    CONSTRAINT fk_michael_chat_peer FOREIGN KEY (peer_user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS michael_admin_log (
    id               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    staff_id         BIGINT UNSIGNED NULL,
    action           VARCHAR(64)     NOT NULL,
    conversation_id  BIGINT UNSIGNED NULL,
    peer_user_id     BIGINT UNSIGNED NULL,
    detail           VARCHAR(500)    NOT NULL DEFAULT '',
    created_at       DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_michael_admin_log_created (created_at),
    KEY idx_michael_admin_log_action (action, created_at),
    CONSTRAINT fk_michael_admin_log_staff FOREIGN KEY (staff_id) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- La cuenta vinculada (config app.michael_ai.username) no usa E2EE: el motor lee el chat en claro.
DELETE uk FROM user_keys uk
 INNER JOIN users u ON u.id = uk.user_id
 WHERE u.username = 'michael';
