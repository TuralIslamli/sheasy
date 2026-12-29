-- SUP-T9 (specs/support-tools.md §5.1): operational audit of the support tools. No FK on user_id: the row must survive
-- the account deletion it records. No column for email, phone, slug or free text (§5.4). Kept 730 days
-- (SupportActionsRetention).
CREATE TABLE support_actions (
    id         uuid        NOT NULL,
    actor      varchar(32) NOT NULL,
    action     varchar(32) NOT NULL,
    user_id    uuid        NULL,
    ticket_no  varchar(10) NOT NULL,
    outcome    varchar(40) NOT NULL,
    at         timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT support_actions_pk PRIMARY KEY (id),
    CONSTRAINT support_actions_actor_ck  CHECK (actor ~ '^[a-z][a-z0-9_-]{1,31}$'),
    CONSTRAINT support_actions_action_ck CHECK (action IN ('find_email','find_slug','find_phone','find_masked',
        'revoke_sessions','change_email','clear_phone','delete_account')),
    CONSTRAINT support_actions_ticket_ck CHECK (ticket_no ~ '^[0-9]{4}-[0-9]{3,5}$'),
    CONSTRAINT support_actions_outcome_ck CHECK (outcome ~ '^[a-z]+$|^[A-Z][A-Z_]+$')
);
CREATE INDEX support_actions_user_idx ON support_actions (user_id, at);
CREATE INDEX support_actions_at_idx ON support_actions (at);
