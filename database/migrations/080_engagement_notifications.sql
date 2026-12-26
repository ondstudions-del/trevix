-- Amplía tipos de notificaciones (grupos, publicaciones de amigos, sugerencias de grupos y contenido de interés)
-- y permite más tipos en suggestion_push_sent sin depender de ENUM rígidos.

ALTER TABLE notifications
    MODIFY COLUMN type VARCHAR(40) NOT NULL;

ALTER TABLE suggestion_push_sent
    MODIFY COLUMN kind VARCHAR(24) NOT NULL;
