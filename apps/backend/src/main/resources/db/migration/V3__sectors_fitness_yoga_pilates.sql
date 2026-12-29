-- FB-09: sectors fitness, yoga, pilates; a business may select all 13.
ALTER TABLE businesses DROP CONSTRAINT businesses_sectors_ck;
ALTER TABLE businesses ADD CONSTRAINT businesses_sectors_ck CHECK (
    sectors <@ ARRAY ['manicure', 'hair_cut', 'hair_color', 'eyelash', 'cosmetology', 'massage', 'makeup',
                      'barber', 'tattoo', 'fitness', 'yoga', 'pilates', 'other']::varchar[]
    AND cardinality(sectors) <= 13
    AND array_position(sectors, NULL) IS NULL
    AND array_has_unique_elements(sectors)
);
