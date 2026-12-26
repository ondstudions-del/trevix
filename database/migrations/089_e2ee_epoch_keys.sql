-- Clave de una época del chat, guardada cuando un participante todavía puede abrirla.
-- Así el servidor lee esos mensajes aunque la clave de identidad de esa época ya no esté en la copia de la cuenta.
CREATE TABLE IF NOT EXISTS e2ee_epoch_keys (
    conversation_id BIGINT UNSIGNED NOT NULL,
    epoch           INT UNSIGNED    NOT NULL,
    blob_data       VARCHAR(255)    NOT NULL,
    updated_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (conversation_id, epoch),
    CONSTRAINT fk_e2ee_epoch_keys_chat FOREIGN KEY (conversation_id) REFERENCES conversations (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
