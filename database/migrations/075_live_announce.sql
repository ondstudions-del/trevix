-- Live: publicación automática al iniciar + tipo de aviso live_started.

ALTER TABLE live_sessions
    ADD COLUMN announce_post_id BIGINT UNSIGNED NULL COMMENT 'Post del feed que anuncia el live (se borra al terminar)'
    AFTER gifts_total_cents;

ALTER TABLE live_sessions
    ADD KEY idx_live_announce_post (announce_post_id);

-- El ENUM completo se actualiza en _migrate_075_live_announce.php (añade live_started sin perder valores).
