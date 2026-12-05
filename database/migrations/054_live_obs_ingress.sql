-- Live por OBS (RTMP Ingress en LiveKit)
ALTER TABLE live_sessions
    MODIFY COLUMN live_mode ENUM('camera', 'voice_chat', 'obs') NOT NULL DEFAULT 'camera',
    ADD COLUMN obs_ingress_id VARCHAR(64) NULL COMMENT 'Ingress LiveKit' AFTER live_mode,
    ADD COLUMN obs_rtmp_url VARCHAR(512) NULL AFTER obs_ingress_id,
    ADD COLUMN obs_stream_key VARCHAR(256) NULL AFTER obs_rtmp_url;