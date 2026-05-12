# Data Models

Status: draft.

## User

- `id`
- `phone_number`
- `email`
- `password_hash`
- `locale`
- `status`
- `created_at`
- `updated_at`

## Master Profile

- `id`
- `user_id`
- `display_name`
- `profession`
- `slug`
- `timezone`
- `created_at`
- `updated_at`

## Client

- `id`
- `master_id`
- `name`
- `phone_number`
- `notes`
- `created_at`
- `updated_at`

## Service

- `id`
- `master_id`
- `name`
- `duration_minutes`
- `price_amount`
- `currency`
- `is_active`
- `created_at`
- `updated_at`

## Appointment

- `id`
- `master_id`
- `client_id`
- `service_id`
- `starts_at`
- `ends_at`
- `status`
- `price_amount`
- `currency`
- `source`
- `notes`
- `created_at`
- `updated_at`

## Transaction

- `id`
- `master_id`
- `appointment_id`
- `type`
- `amount`
- `currency`
- `occurred_at`
- `notes`

## Subscription

- `id`
- `master_id`
- `plan`
- `status`
- `provider`
- `provider_customer_id`
- `provider_subscription_id`
- `current_period_ends_at`

