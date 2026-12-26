-- 080 no llegó a aplicarse en notifications: los tipos nuevos se guardaban vacíos («tiene actividad nueva»).
ALTER TABLE notifications
    MODIFY COLUMN type VARCHAR(40) NOT NULL;

-- Recupera los avisos guardados sin tipo.
UPDATE notifications n
JOIN entity_verification_requests r ON r.id = n.ref_id AND r.requester_id = n.user_id
SET n.type = IF(r.status = 'rejected', 'entity_verification_rejected', 'entity_verification_approved')
WHERE n.type = '' AND n.actor_id IS NULL AND r.status IN ('approved', 'rejected');

UPDATE notifications n
SET n.type = IF(EXISTS (SELECT 1 FROM conversation_participants cp WHERE cp.conversation_id = n.ref_id AND cp.user_id = n.user_id),
                'group_added', 'suggest_group')
WHERE n.type = '' AND n.actor_id IS NOT NULL AND n.ref_id IS NOT NULL AND n.post_id IS NULL
  AND EXISTS (SELECT 1 FROM conversations c WHERE c.id = n.ref_id AND c.type = 'group');

UPDATE notifications n
SET n.type = IF(EXISTS (SELECT 1 FROM follows f WHERE f.follower_id = n.user_id AND f.following_id = n.actor_id),
                'friend_post', 'suggest_post')
WHERE n.type = '' AND n.actor_id IS NOT NULL AND n.post_id IS NOT NULL;

DELETE FROM notifications WHERE type = '';

-- Cuentas ancladas: toda cuenta nueva las sigue al registrarse.
CREATE TABLE IF NOT EXISTS anchored_accounts (
    user_id     BIGINT UNSIGNED NOT NULL,
    added_by    BIGINT UNSIGNED NULL,
    created_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id),
    CONSTRAINT fk_anchored_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT fk_anchored_by FOREIGN KEY (added_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
