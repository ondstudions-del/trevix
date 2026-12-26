-- Grupos: rol de moderador y opción para que los nuevos miembros vean los mensajes anteriores.

ALTER TABLE conversation_participants
    MODIFY COLUMN role ENUM('owner', 'admin', 'moderator', 'member') NOT NULL DEFAULT 'member' COMMENT 'Rol en el grupo';

ALTER TABLE conversations
    ADD COLUMN history_visible TINYINT(1) NOT NULL DEFAULT 0 COMMENT 'Grupos: los nuevos miembros ven los mensajes anteriores' AFTER send_policy;
