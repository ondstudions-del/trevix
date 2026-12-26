-- REGALOS DE NAVIDAD: temporadas (1 dic → 1 ene), árboles por persona y temporada, regalos secretos con el dinero
-- retenido hasta que quien recibe los abre, y libro mayor (una fila por gift + tipo: nunca se acredita dos veces).
-- Los ENUM de wallet_transactions.type (xmas_gift_sent, xmas_gift_opened, xmas_gift_refund) y notifications.type
-- (xmas_gift, xmas_open) se amplían en _migrate_079_xmas.php leyendo el tipo actual (cada servidor tiene su lista).

CREATE TABLE IF NOT EXISTS xmas_seasons (
    id          INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    year        SMALLINT UNSIGNED NOT NULL COMMENT 'Año de diciembre',
    starts_at   DATETIME        NOT NULL COMMENT 'Hora local (xmas_timezone)',
    ends_at     DATETIME        NOT NULL COMMENT 'Desde aquí se abren los regalos',
    is_enabled  TINYINT(1)      NOT NULL DEFAULT 1,
    opened_notified_at DATETIME NULL COMMENT 'Aviso «ES HORA DE ABRIR» enviado',
    created_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_xmas_season_year (year)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS xmas_trees (
    id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    season_id    INT UNSIGNED    NOT NULL,
    user_id      BIGINT UNSIGNED NOT NULL,
    post_id      BIGINT UNSIGNED NULL,
    message      VARCHAR(500)    NULL,
    cover_path   VARCHAR(255)    NULL,
    gifts_count  INT UNSIGNED    NOT NULL DEFAULT 0,
    created_at   DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_xmas_tree_owner (season_id, user_id),
    UNIQUE KEY uq_xmas_tree_post (post_id),
    KEY idx_xmas_tree_user (user_id),
    CONSTRAINT fk_xmas_tree_season FOREIGN KEY (season_id) REFERENCES xmas_seasons (id) ON DELETE CASCADE,
    CONSTRAINT fk_xmas_tree_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT fk_xmas_tree_post FOREIGN KEY (post_id) REFERENCES posts (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS xmas_gifts (
    id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    season_id       INT UNSIGNED    NOT NULL,
    tree_id         BIGINT UNSIGNED NOT NULL,
    sender_id       BIGINT UNSIGNED NULL,
    recipient_id    BIGINT UNSIGNED NOT NULL,
    batch_key       CHAR(32)        NOT NULL COMMENT 'Idempotencia del envío (la app reintenta con la misma clave)',
    batch_index     TINYINT UNSIGNED NOT NULL DEFAULT 0,
    price_cents     INT UNSIGNED    NOT NULL,
    commission_pct  TINYINT UNSIGNED NOT NULL,
    net_cents       INT UNSIGNED    NOT NULL,
    color           VARCHAR(20)     NOT NULL,
    size            VARCHAR(20)     NOT NULL,
    texture         VARCHAR(20)     NOT NULL,
    bow             VARCHAR(20)     NOT NULL,
    note            VARCHAR(500)    NULL,
    note_flagged    TINYINT(1)      NOT NULL DEFAULT 0,
    is_demo         TINYINT(1)      NOT NULL DEFAULT 0 COMMENT 'Monedero infinito de admin: no mueve dinero real',
    status          ENUM('pending', 'opened', 'credited', 'refunded') NOT NULL DEFAULT 'pending',
    opened_at       DATETIME        NULL,
    credited_at     DATETIME        NULL,
    refunded_at     DATETIME        NULL,
    refund_reason   VARCHAR(255)    NULL,
    created_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_xmas_gift_batch (sender_id, batch_key, batch_index),
    KEY idx_xmas_gift_tree (tree_id, id),
    KEY idx_xmas_gift_recipient (recipient_id, status),
    KEY idx_xmas_gift_sender (sender_id, id),
    KEY idx_xmas_gift_season (season_id, status),
    CONSTRAINT fk_xmas_gift_season FOREIGN KEY (season_id) REFERENCES xmas_seasons (id) ON DELETE CASCADE,
    CONSTRAINT fk_xmas_gift_tree FOREIGN KEY (tree_id) REFERENCES xmas_trees (id) ON DELETE CASCADE,
    CONSTRAINT fk_xmas_gift_sender FOREIGN KEY (sender_id) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT fk_xmas_gift_recipient FOREIGN KEY (recipient_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS xmas_ledger (
    id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    gift_id         BIGINT UNSIGNED NOT NULL,
    user_id         BIGINT UNSIGNED NULL,
    kind            ENUM('hold', 'release', 'commission', 'refund') NOT NULL,
    amount_cents    INT             NOT NULL,
    wallet_tx_id    BIGINT UNSIGNED NULL,
    created_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_xmas_ledger_once (gift_id, kind),
    KEY idx_xmas_ledger_kind (kind, created_at),
    CONSTRAINT fk_xmas_ledger_gift FOREIGN KEY (gift_id) REFERENCES xmas_gifts (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
