-- Traducción automática de los chats: traducción guardada por mensaje e idioma (solo mensajes sin cifrar; los cifrados
-- se traducen sin guardarse en el servidor).

CREATE TABLE IF NOT EXISTS message_translations (
    message_id   BIGINT UNSIGNED NOT NULL,
    lang         VARCHAR(8) NOT NULL,
    body_hash    CHAR(40) NOT NULL COMMENT 'sha1 del texto original: si se edita, se vuelve a traducir',
    source_lang  VARCHAR(8) NULL,
    body         TEXT NULL COMMENT 'NULL si el mensaje ya estaba en ese idioma',
    created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (message_id, lang),
    CONSTRAINT fk_message_translations_message FOREIGN KEY (message_id) REFERENCES messages (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
