-- OND-ADS: CTA «Suscribirse» y destino (usuario @, enlace mailto, etc.).
ALTER TABLE ad_campaigns
    MODIFY cta ENUM('learn_more', 'shop', 'visit', 'sign_up', 'contact', 'subscribe') NULL,
    ADD COLUMN cta_target VARCHAR(80) NULL AFTER cta;