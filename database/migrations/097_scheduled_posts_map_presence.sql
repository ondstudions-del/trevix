-- Publicaciones programadas, mapa de la última ubicación y presencia más precisa

ALTER TABLE posts
    MODIFY COLUMN status ENUM('published', 'hidden', 'removed', 'scheduled') NOT NULL DEFAULT 'published';

ALTER TABLE posts
    ADD COLUMN scheduled_at DATETIME NULL COMMENT 'Publicaciones programadas: cuándo se publican' AFTER status,
    ADD COLUMN schedule_meta JSON NULL COMMENT 'Datos que se aplican al publicar una programada' AFTER scheduled_at,
    ADD KEY idx_posts_scheduled (status, scheduled_at);

ALTER TABLE users
    ADD COLUMN presence_away TINYINT(1) NOT NULL DEFAULT 0 COMMENT 'Salió de la app: last_seen_at conserva la hora real' AFTER last_seen_at;

ALTER TABLE user_chat_settings
    ADD COLUMN map_audience ENUM('friends', 'followers', 'nobody') NOT NULL DEFAULT 'friends',
    ADD COLUMN map_consent_at DATETIME NULL COMMENT 'Aceptó compartir su ubicación en el mapa';

CREATE TABLE IF NOT EXISTS user_locations (
    user_id     BIGINT UNSIGNED NOT NULL,
    lat         DECIMAL(9,6)    NOT NULL,
    lng         DECIMAL(9,6)    NOT NULL,
    accuracy    INT UNSIGNED    NULL COMMENT 'Metros',
    place       VARCHAR(120)    NULL,
    updated_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id),
    CONSTRAINT fk_user_locations_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
