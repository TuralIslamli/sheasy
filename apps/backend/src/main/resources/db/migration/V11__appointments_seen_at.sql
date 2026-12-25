ALTER TABLE appointments ADD COLUMN seen_at timestamptz;
UPDATE appointments SET seen_at = now() WHERE source = 'online';
ALTER TABLE appointments ADD CONSTRAINT appointments_seen_ck CHECK (seen_at IS NULL OR source = 'online');
