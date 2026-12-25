# ADR 0020: Recoverable local saves and bounded rewards

## Status

Accepted. ADR 0027 extends the save format to version 2 while preserving version-1 import and the generation recovery rules.

## Context

Local saves were atomically replaced, but a missing or corrupt primary file
made the entire slot unavailable. Currency transactions could raise the
wallet above the exact integer range accepted by save validation. Combat
reward aggregation and progression also belonged directly to exploration.

## Decision

- Keep version-1 saves and the original package-scoped filename. Before
  replacing a validated primary save, atomically copy its exact JSON text to
  the adjacent `.bak` generation. A broken or missing primary never rotates
  over a valid backup. A failed backup write aborts the primary write.
- Prefer the primary at load time and try the backup only when the primary
  is missing, invalid or incompatible. Display a localized recovery message.
  A backup alone enables Load. Do not load an unfinished temporary file or
  silently rewrite a recovered save; explicit saving still controls progress.
- Apply locale data for save validation without copying sprite definitions.
  The original package and the shared visual atlas are unchanged.
- Use the exact interoperable JSON integer limit for both commerce and saves.
  Reject a sale that would exceed that limit before removing an item.
  Credit only the remaining wallet capacity when granting battle gold and
  report the actual credited amount. Preserve the reward RNG sequence.
- Extract battle reward aggregation and party progression into a reusable
  module. Exploration keeps lifecycle, fixed encounter markers and localized
  messages. Share the equipment-derived maximum HP calculation across setup,
  save restoration and equipment updates.

## Consequences

A damaged primary can recover the most recent valid previous generation,
not necessarily the latest progress. The recovery mechanism is not cloud
backup, autosave, or a guarantee against storage/device failure. A failed
primary replacement may leave the backup identical to the still-valid
primary. The JSON contract and ordinary gameplay remain compatible.
Save and reward boundary tests cover the exact numeric limit, interrupted
backup rotation, backup-only recovery and rejection of two corrupt files.
