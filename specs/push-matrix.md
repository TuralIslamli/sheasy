# Push Matrix

Status: draft.

## Events

| Event | Recipient | Timing | Channel | Notes |
|---|---|---:|---|---|
| Appointment created | Master | immediate | push | Public booking or manual creation |
| Appointment reminder | Client | 24h before | push/SMS | Pro feature |
| Appointment reminder | Client | 1h before | push/SMS | Pro feature |
| Appointment cancelled | Master | immediate | push | Public booking flow |
| Subscription activated | Master | immediate | push | Pro payment success |

## Rules

- Do not send client reminders without master opt-in.
- Do not include sensitive notes in push body.
- Store device tokens per user/device.

