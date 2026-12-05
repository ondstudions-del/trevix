-- Portada personalizada de listas de reproducción (Alpha 3.0.20).
ALTER TABLE playlists ADD COLUMN cover_path VARCHAR(500) NULL AFTER description;
ALTER TABLE playlists ADD COLUMN cover_custom TINYINT(1) NOT NULL DEFAULT 0 AFTER cover_path;