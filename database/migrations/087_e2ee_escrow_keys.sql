-- Historial de copias de la clave de los chats: al cambiar de clave se conserva la anterior para seguir leyendo
-- los mensajes cifrados con ella (el servidor abre la época con la copia de cualquier participante que la tenga).
CREATE TABLE IF NOT EXISTS e2ee_escrow_keys (
    user_id    BIGINT UNSIGNED NOT NULL,
    key_id     INT UNSIGNED    NOT NULL,
    blob_data  VARCHAR(255)    NOT NULL,
    updated_at DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, key_id),
    CONSTRAINT fk_e2ee_escrow_keys_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO e2ee_escrow_keys (user_id, key_id, blob_data, updated_at)
SELECT user_id, key_id, blob_data, updated_at FROM e2ee_escrow;
