-- Live: audiencia en sala (invitar desde espectadores) y marcador +18.

ALTER TABLE live_sessions
    ADD COLUMN is_adult TINYINT(1) NOT NULL DEFAULT 0 COMMENT 'Contenido para adultos (+18)' AFTER live_mode;

CREATE TABLE IF NOT EXISTS live_session_audience (
    session_id BIGINT UNSIGNED NOT NULL,
    user_id    INT UNSIGNED    NOT NULL,
    joined_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_seen  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (session_id, user_id),
    KEY idx_live_audience_seen (session_id, last_seen)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;