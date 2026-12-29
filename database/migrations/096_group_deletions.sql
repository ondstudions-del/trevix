-- Eliminación de grupos: el grupo queda en revisión del equipo antes de borrarse

CREATE TABLE IF NOT EXISTS group_deletions (
    id               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    conversation_id  BIGINT UNSIGNED NULL COMMENT 'Grupo en revisión (NULL cuando ya se borró)',
    group_id         BIGINT UNSIGNED NOT NULL COMMENT 'Id original del grupo',
    title            VARCHAR(80)     NULL,
    requested_by     BIGINT UNSIGNED NULL,
    members_count    INT UNSIGNED    NOT NULL DEFAULT 0,
    staff            JSON            NOT NULL COMMENT 'Creador, administradores y moderadores al pedir la eliminación',
    status           ENUM('pending', 'resolved') NOT NULL DEFAULT 'pending',
    decision         ENUM('clean', 'restrict', 'suspend', 'delete') NULL,
    category         VARCHAR(30)     NULL,
    reason           VARCHAR(255)    NULL,
    parts            JSON            NULL,
    duration_hours   INT UNSIGNED    NULL,
    sanctioned       JSON            NULL,
    reviewed_by      BIGINT UNSIGNED NULL,
    reviewed_at      DATETIME        NULL,
    created_at       DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_group_deletions_conversation (conversation_id),
    KEY idx_group_deletions_status (status, created_at),
    CONSTRAINT fk_group_deletions_conversation FOREIGN KEY (conversation_id) REFERENCES conversations (id) ON DELETE SET NULL,
    CONSTRAINT fk_group_deletions_requester FOREIGN KEY (requested_by) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT fk_group_deletions_reviewer FOREIGN KEY (reviewed_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
