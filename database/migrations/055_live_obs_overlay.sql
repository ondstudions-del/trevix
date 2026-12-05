-- OBS: staging RTMP antes de «Iniciar LIVE» + token para Browser Source (comentarios/regalos).
CREATE TABLE IF NOT EXISTS live_obs_staging (
    host_user_id    BIGINT UNSIGNED NOT NULL PRIMARY KEY,
    room_name       VARCHAR(128)    NOT NULL,
    obs_ingress_id  VARCHAR(64)     NULL,
    obs_rtmp_url    VARCHAR(512)    NULL,
    obs_stream_key  VARCHAR(256)    NULL,
    updated_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_live_obs_staging_host FOREIGN KEY (host_user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

ALTER TABLE live_sessions
    ADD COLUMN obs_overlay_token VARCHAR(64) NULL AFTER obs_stream_key;