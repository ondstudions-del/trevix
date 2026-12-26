-- Copia de la clave de los chats cifrada con el secreto del servidor (config/e2ee.credentials.php): cualquier sesión
-- abierta de la cuenta la recupera sin PIN ni contraseña y los avisos muestran el mensaje.
CREATE TABLE IF NOT EXISTS e2ee_escrow (
    user_id    BIGINT UNSIGNED NOT NULL,
    key_id     INT UNSIGNED    NOT NULL,
    blob_data  VARCHAR(255)    NOT NULL,
    updated_at DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id),
    CONSTRAINT fk_e2ee_escrow_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
