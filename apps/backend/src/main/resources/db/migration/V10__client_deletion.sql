-- CLIENT-02 (D-211), data-models §8-10: a deleted client leaves its appointments (the income) without a client.
ALTER TABLE appointments
    ALTER COLUMN client_id DROP NOT NULL,
    DROP CONSTRAINT appointments_client_fk,
    ADD CONSTRAINT appointments_client_fk FOREIGN KEY (business_id, client_id) REFERENCES clients (business_id, id) ON DELETE SET NULL (client_id);
ALTER TABLE online_bookings ALTER COLUMN client_phone_hash DROP NOT NULL;
