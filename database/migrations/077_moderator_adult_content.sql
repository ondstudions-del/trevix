-- Moderación +18 / contenido explícito en perfiles y publicaciones.
ALTER TABLE users
    ADD COLUMN is_adult TINYINT(1) NOT NULL DEFAULT 0
        COMMENT 'Perfil marcado +18 o explícito (moderación)' AFTER is_verified,
    ADD COLUMN adult_label ENUM('adult', 'explicit') NULL
        COMMENT 'adult = +18 · explicit = contenido explícito' AFTER is_adult;

ALTER TABLE posts
    ADD COLUMN adult_label ENUM('adult', 'explicit') NULL
        COMMENT 'adult = +18 · explicit = contenido explícito' AFTER adult_source;
