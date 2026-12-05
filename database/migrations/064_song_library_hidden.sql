-- Ocultar en biblioteca sin quitar el audio en reels ya publicados.
ALTER TABLE songs
    ADD COLUMN library_hidden TINYINT(1) NOT NULL DEFAULT 0
    COMMENT 'No aparece en biblioteca; sigue sonando donde ya se usó'
    AFTER uses_count;

UPDATE songs SET library_hidden = 1 WHERE status = 'removed';
UPDATE songs SET status = 'published' WHERE status = 'removed';