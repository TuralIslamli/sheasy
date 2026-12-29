-- FB-10 (D-152), data-models §6.4–6.5. V8 belongs to FB-11.

-- §6.4 special_days: working hours of one local date (Asia/Baku) that replace the weekly hours of that date
CREATE TABLE special_days (
    business_id uuid        NOT NULL,
    local_date  date        NOT NULL,
    start_time  time        NOT NULL,
    end_time    time        NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    updated_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT special_days_pk PRIMARY KEY (business_id, local_date),
    CONSTRAINT special_days_business_fk FOREIGN KEY (business_id) REFERENCES businesses (id) ON DELETE CASCADE,
    CONSTRAINT special_days_grid CHECK (
        extract(MINUTE FROM start_time)::int % 15 = 0 AND extract(SECOND FROM start_time) = 0
        AND extract(MINUTE FROM end_time)::int % 15 = 0 AND extract(SECOND FROM end_time) = 0),
    CONSTRAINT special_days_order CHECK (start_time < end_time AND end_time <= '23:45')
);

-- §6.5 special_day_breaks (0–3 per date, inside the hours, no overlap: enforced by the application)
CREATE TABLE special_day_breaks (
    id          uuid        NOT NULL,
    business_id uuid        NOT NULL,
    local_date  date        NOT NULL,
    start_time  time        NOT NULL,
    end_time    time        NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT special_day_breaks_pk PRIMARY KEY (id),
    CONSTRAINT special_day_breaks_day FOREIGN KEY (business_id, local_date)
        REFERENCES special_days (business_id, local_date) ON DELETE CASCADE,
    CONSTRAINT special_day_breaks_grid CHECK (
        extract(MINUTE FROM start_time)::int % 15 = 0 AND extract(SECOND FROM start_time) = 0
        AND extract(MINUTE FROM end_time)::int % 15 = 0 AND extract(SECOND FROM end_time) = 0),
    CONSTRAINT special_day_breaks_order CHECK (start_time < end_time)
);
CREATE INDEX special_day_breaks_by_day ON special_day_breaks (business_id, local_date, start_time);
