-- FB-05, D-107: a service can be hidden from the public booking page while it stays in the appointment form.
ALTER TABLE services ADD COLUMN public_visible boolean NOT NULL DEFAULT true;
-- The mobile switch «Online qeyddə göstər» moves from is_active to public_visible (FB-05, D-107):
-- a service the master switched off stays hidden online and comes back to the appointment form.
UPDATE services SET public_visible = false, is_active = true WHERE NOT is_active;
