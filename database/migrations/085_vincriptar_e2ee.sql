-- VINCRIPTAR: el teléfono nuevo manda su clave pública efímera y el que autoriza deja la clave de los chats
-- cifrada para ella (el servidor no puede abrirla). La caja se entrega una sola vez junto con el token.
ALTER TABLE device_link_challenges
    ADD COLUMN guest_e2ee_public VARCHAR(64) NULL AFTER guest_ip,
    ADD COLUMN e2ee_box TEXT NULL AFTER guest_e2ee_public;
