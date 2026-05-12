# Voice Flow

Status: draft.

## Goal

Allow Pro masters to create appointments by voice.

## Flow

1. Master opens voice bottom sheet.
2. Mobile records short audio.
3. Mobile uploads audio to `POST /v1/appointments/voice`.
4. Backend transcribes with Whisper.
5. Backend extracts date, time, service, client, and notes.
6. Backend returns a draft appointment.
7. Master confirms or edits manually.

## Constraints

- Voice is Pro-only.
- Never auto-create without explicit confirmation.
- Keep audio retention minimal and documented.
- Test AZ/RU mixed speech before release.

