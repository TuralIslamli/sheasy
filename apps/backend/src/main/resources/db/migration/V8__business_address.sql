-- FB-11: optional master address (personal data) and who sees it.
ALTER TABLE businesses
    ADD COLUMN address varchar(200) NULL,
    ADD COLUMN address_visibility varchar(16) NOT NULL DEFAULT 'after_booking',
    ADD CONSTRAINT businesses_address_len CHECK (address IS NULL OR char_length(address) >= 5),
    ADD CONSTRAINT businesses_address_visibility CHECK (address_visibility IN ('after_booking', 'public'));
