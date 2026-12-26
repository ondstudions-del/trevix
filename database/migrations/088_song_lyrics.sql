-- Letra opcional de una canción, para mostrarla en las publicaciones con música.
ALTER TABLE songs
    ADD COLUMN lyrics TEXT NULL AFTER featuring;
