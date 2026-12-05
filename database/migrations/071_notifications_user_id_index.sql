-- Acelera la bandeja: listado por user_id ORDER BY id DESC.
ALTER TABLE notifications
    ADD KEY idx_notifications_user_id (user_id, id);
