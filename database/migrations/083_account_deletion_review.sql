-- Eliminación de cuentas con 30 días de espera, retención legal, códigos de verificador y apelaciones.

ALTER TABLE users
    MODIFY status ENUM('active', 'suspended', 'deactivated', 'pending_deletion', 'deleted') NOT NULL DEFAULT 'active';

ALTER TABLE users
    ADD COLUMN deletion_requested_at DATETIME NULL,
    ADD COLUMN deletion_purge_at DATETIME NULL COMMENT 'Fecha en la que se borra por completo (si no hay retención legal)',
    ADD COLUMN deletion_source ENUM('self', 'staff', 'system') NULL,
    ADD COLUMN deletion_by BIGINT UNSIGNED NULL,
    ADD COLUMN deletion_reason VARCHAR(255) NULL,
    ADD COLUMN deletion_prev_status VARCHAR(20) NULL,
    ADD COLUMN legal_hold_at DATETIME NULL COMMENT 'Retención legal: no se borra mientras esté activa',
    ADD COLUMN legal_hold_reason VARCHAR(255) NULL,
    ADD KEY idx_users_deletion (status, deletion_purge_at);

ALTER TABLE appeals
    MODIFY type ENUM('suspension', 'warning', 'deletion') NOT NULL;

-- Códigos que el equipo entrega a un verificador para revisar una cuenta en fase de eliminación.
CREATE TABLE IF NOT EXISTS deletion_access_codes (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    user_id     BIGINT UNSIGNED NOT NULL,
    created_by  BIGINT UNSIGNED NULL,
    code_hash   CHAR(64)        NOT NULL,
    purpose     VARCHAR(255)    NULL,
    expires_at  DATETIME        NOT NULL,
    used_by     BIGINT UNSIGNED NULL,
    used_at     DATETIME        NULL,
    created_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_deletion_codes_hash (code_hash),
    KEY idx_deletion_codes_user (user_id),
    KEY idx_deletion_codes_used (used_by, used_at),
    CONSTRAINT fk_deletion_codes_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Constancia de las cuentas borradas por completo (queda aunque la cuenta ya no exista).
CREATE TABLE IF NOT EXISTS account_deletion_log (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    user_id       BIGINT UNSIGNED NOT NULL,
    username      VARCHAR(30)     NOT NULL,
    email_hash    CHAR(64)        NULL,
    source        ENUM('self', 'staff', 'system') NULL,
    deleted_by    BIGINT UNSIGNED NULL,
    reason        VARCHAR(255)    NULL,
    requested_at  DATETIME        NULL,
    reviews       INT UNSIGNED    NOT NULL DEFAULT 0,
    purged_at     DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_deletion_log_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
