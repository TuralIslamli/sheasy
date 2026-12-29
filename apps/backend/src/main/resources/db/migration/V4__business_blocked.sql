-- SUP-T5: support block of a master's public page (impersonation, someone else's phone; D-76).
-- Set and cleared only by an engineer via SQL (docs/ops/support-runbook.md); no API writes it.
-- Blocked = public profile, slots and booking answer 404 MASTER_NOT_FOUND like an unknown slug; slugs stay reserved.
ALTER TABLE businesses ADD COLUMN blocked_at timestamptz;
