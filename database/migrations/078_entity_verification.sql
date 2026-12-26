-- Solicitudes de verificado para comunidades y grupos + distintivo en grupos.
ALTER TABLE conversations
    ADD COLUMN is_verified TINYINT(1) NOT NULL DEFAULT 0 COMMENT 'Distintivo de grupo verificado'
    AFTER send_policy;

CREATE TABLE IF NOT EXISTS entity_verification_requests (
    id               BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    subject_type     ENUM('community', 'group') NOT NULL,
    subject_id       BIGINT UNSIGNED NOT NULL,
    requester_id     BIGINT UNSIGNED NOT NULL,
    note             VARCHAR(500)    NULL,
    status           ENUM('pending', 'approved', 'rejected', 'cancelled') NOT NULL DEFAULT 'pending',
    reviewed_by      BIGINT UNSIGNED NULL,
    reviewed_at      DATETIME        NULL,
    decision_note    VARCHAR(255)    NULL,
    created_at       DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_evr_status (status, created_at),
    KEY idx_evr_subject (subject_type, subject_id, created_at),
    KEY idx_evr_requester (requester_id),
    CONSTRAINT fk_evr_requester FOREIGN KEY (requester_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT fk_evr_reviewer FOREIGN KEY (reviewed_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
