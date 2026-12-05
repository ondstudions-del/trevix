-- TREVIX · Mensajes con context «pet_emote»

ALTER TABLE messages
    MODIFY COLUMN context ENUM('story_reaction', 'note_reply', 'gift', 'gift_thanks', 'pet_emote') NULL
    COMMENT 'Reacción a historia, nota, regalo, agradecimiento de regalo o emote de mascota 3D';