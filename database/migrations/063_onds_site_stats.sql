-- Portal OND-S (ond-s.com): contador de visitas del sitio corporativo.
CREATE TABLE IF NOT EXISTS onds_site_stats (
    id                 TINYINT UNSIGNED NOT NULL PRIMARY KEY DEFAULT 1,
    total_pageviews    BIGINT UNSIGNED NOT NULL DEFAULT 0,
    unique_visitors    BIGINT UNSIGNED NOT NULL DEFAULT 0,
    updated_at         DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT INTO onds_site_stats (id, total_pageviews, unique_visitors) VALUES (1, 0, 0)
    ON DUPLICATE KEY UPDATE id = id;

CREATE TABLE IF NOT EXISTS onds_site_visitors (
    visitor_key        CHAR(64)        NOT NULL,
    first_seen_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_seen_at       DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (visitor_key),
    KEY idx_onds_visitors_last (last_seen_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;