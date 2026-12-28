-- Grupos: oculta en el chat los avisos de acciones (entradas, salidas, cambios de ajustes).

ALTER TABLE conversations
    ADD COLUMN hide_actions TINYINT(1) NOT NULL DEFAULT 0 COMMENT 'Grupos: no muestra los avisos de acciones en el chat' AFTER history_visible;
