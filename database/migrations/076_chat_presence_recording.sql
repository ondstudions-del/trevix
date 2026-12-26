-- Presencia en chat: escribiendo / grabando audio (además de typing_at).
ALTER TABLE conversation_participants
    ADD COLUMN presence_state VARCHAR(16) NULL COMMENT 'typing | recording | NULL' AFTER typing_at;
