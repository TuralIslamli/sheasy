-- SUP-T7 / SUP-T8 (support runbook §8, data-models §11a): one row per confirmed change of the account email.
-- Addresses are stored only as HMAC-SHA256(HMAC_SECRET, lower-cased email), never in plain text. Rows older than 90 days
-- are deleted by EmailChangeLogRetention; rows of a deleted user go with the user (D-46).
CREATE TABLE email_change_log (
    id             uuid        NOT NULL,
    user_id        uuid        NOT NULL,
    changed_at     timestamptz NOT NULL,
    old_email_hash varchar(64) NOT NULL,
    new_email_hash varchar(64) NOT NULL,
    created_at     timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT email_change_log_pk PRIMARY KEY (id),
    CONSTRAINT email_change_log_user_fk FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT email_change_log_old_hash_ck CHECK (old_email_hash ~ '^[0-9a-f]{64}$'),
    CONSTRAINT email_change_log_new_hash_ck CHECK (new_email_hash ~ '^[0-9a-f]{64}$')
);
CREATE INDEX email_change_log_user_changed_idx ON email_change_log (user_id, changed_at);
CREATE INDEX email_change_log_changed_idx ON email_change_log (changed_at);
