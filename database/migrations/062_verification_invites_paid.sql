-- Verificado: referidos en registro, vía de pago anual y ruta de solicitud.

ALTER TABLE users
    ADD COLUMN invited_by_user_id BIGINT UNSIGNED NULL AFTER birth_date,
    ADD KEY idx_users_invited_by (invited_by_user_id),
    ADD CONSTRAINT fk_users_invited_by FOREIGN KEY (invited_by_user_id) REFERENCES users (id) ON DELETE SET NULL;

CREATE TABLE IF NOT EXISTS verification_paid_access (
    user_id    BIGINT UNSIGNED NOT NULL,
    expires_at DATETIME        NOT NULL,
    fee_cents  INT UNSIGNED    NOT NULL DEFAULT 0,
    updated_at DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id),
    CONSTRAINT fk_verification_paid_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

ALTER TABLE verification_requests
    ADD COLUMN apply_path ENUM('organic', 'paid') NOT NULL DEFAULT 'organic' AFTER posts_counted,
    ADD COLUMN fee_cents INT UNSIGNED NOT NULL DEFAULT 0 AFTER apply_path,
    ADD COLUMN fee_paid TINYINT(1) NOT NULL DEFAULT 0 AFTER fee_cents;