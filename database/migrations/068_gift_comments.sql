-- Regalos visibles en comentarios de posts/reels.
ALTER TABLE comments
    ADD COLUMN gift_send_id BIGINT UNSIGNED NULL COMMENT 'Regalo enviado sobre la publicación' AFTER gif_title,
    ADD KEY idx_comments_gift_send (gift_send_id),
    ADD CONSTRAINT fk_comments_gift_send FOREIGN KEY (gift_send_id) REFERENCES gift_sends (id) ON DELETE SET NULL;
