# Editing a past session's times — design

Date: 2026-12-14 · Size: small change

## Intent

Mathéo sometimes forgets to stop a session, starts it late, or redoes it afterwards. The recorded start/end are then wrong,
and the duration feeds stats, training load (minutes × RPE), history and the journal. He wants to fix the times from the
history, after the session is finished.

## Goals

- In History → session detail → « Modifier », a « Horaires » section with « Début » (date + time) and « Fin » (date + time),
  and the computed duration shown below (« 1 h 12 »).
- Saving updates `startedAt`, `endedAt` and `durationMinutes`.
- Set completion times are rescaled into the new window (order and relative spacing kept), so dated goals stay right.
- Records are recomputed and other tabs reload, as an existing correction does.
- If the session was written to Apple Health, the old workout is deleted and rewritten with the new times and energy.

## Non-goals

- Editing an in-progress session.
- Editing runs/rides read from Apple Health (the history only shows strength sessions).
- Any schema change (fields already exist; no CloudKit deploy needed).

## Anti-goals

- A failed Apple Health rewrite must never lose the correction: Pulse keeps the new times, without a Health workout.
- Saving must never leave a Health workout behind that Pulse can no longer delete.

## Constraints

- Rejected: end at or before start, end in the future. The message shows inside the sheet; « Enregistrer » does nothing.
- The duration is rounded to the minute, like a finished live session.
- Times shown and picked in the environment calendar.

## Approaches

- **Start + end (chosen).** Each case is one field: forgot to stop → end; started late → start. Duration is derived.
- Start + duration in minutes (like « Saisir une séance passée »). Rejected: for a forgotten stop the user has to work out the
  real duration themselves.

## Left to the builder

- Exact picker layout; the « Fin » picker shows the date so a session crossing midnight works.
- Rescaling rule for set times (linear map from old window to new, clamped inside it; sets without a time stay without).
- Where the Health rewrite lives (the exporter already has `export` and `removeWorkout`).
