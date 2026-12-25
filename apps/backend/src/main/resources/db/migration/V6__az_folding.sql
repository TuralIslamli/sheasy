-- TECH-07 (D-70): one Azerbaijani folding for service-name uniqueness and client search — case-insensitive,
-- ə→e, ı→i, İ→i, ş→s, ç→c, ğ→g, ö→o, ü→u. lower() alone maps I to i but keeps ı, so «Iş» and «ış» differed.
CREATE FUNCTION az_fold(text) RETURNS text
    LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
    RETURN lower(translate($1, 'İIıƏəŞşÇçĞğÖöÜü', 'iiieessccggoouu'));

-- Fails if a business already has two non-deleted services whose names fold to the same key.
DROP INDEX services_business_name_uq;
CREATE UNIQUE INDEX services_business_name_uq ON services (business_id, az_fold(name)) WHERE deleted_at IS NULL;

-- Azerbaijani alphabetical order for client names (A B C Ç D E Ə F G Ğ H X I İ J K Q L M N O Ö P R S Ş T U Ü V Y Z),
-- instead of the byte order of the libc collation of postgres:16-alpine.
CREATE COLLATION az (provider = icu, locale = 'az');
