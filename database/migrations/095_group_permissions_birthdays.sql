-- Permisos de los miembros de los grupos y cartas de cumpleaños

ALTER TABLE conversations
    ADD COLUMN member_permissions JSON NULL COMMENT 'Grupos: lo que pueden hacer los miembros' AFTER hide_actions;

CREATE TABLE IF NOT EXISTS birthday_letters (
    id          BIGINT UNSIGNED   NOT NULL AUTO_INCREMENT,
    user_id     BIGINT UNSIGNED   NOT NULL,
    year        SMALLINT UNSIGNED NOT NULL,
    design      TINYINT UNSIGNED  NOT NULL DEFAULT 0,
    note        TINYINT UNSIGNED  NOT NULL DEFAULT 0,
    opened_at   DATETIME          NULL,
    created_at  DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_birthday_letters_year (user_id, year),
    CONSTRAINT fk_birthday_letters_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
