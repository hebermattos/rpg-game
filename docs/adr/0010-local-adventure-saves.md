# ADR 0010: Local exploration saves and title menu

## Status

Accepted.

## Decision

Adventure packages enter a generic title screen before character selection. Title
art is optional, referenced relative to the manifest, and presentation strings,
colors, fonts and layout remain configurable. Legacy world-only packages retain
their original flow.

Use a versioned, bounded JSON snapshot in Godot's private application data directory,
one file per manifest ID. Save on explicit request during exploration only.
The snapshot stores mutable gameplay data and stable IDs, not skill definitions,
node trees, textures, executable objects or presentation state. Rebuild a new party
and adventure from trusted package definitions before validating saved values,
including equipment compatibility, formation, resource limits, encounter references
and the walkable map cell. Commit the new state only after validation succeeds.
Use decimal strings for 64-bit RNG state to avoid JSON floating-point precision loss.
Write a temporary file, flush and close it, then rename over the existing slot;
failed validation or replacement leaves the previous save intact.

## Consequences

Offline loading restores gameplay progress without requiring additional services.
There is no automatic save, cloud sync, mid-battle save, or multiple-slot UI in the
initial version. Save format versions are rejected until a migration is implemented.
Content changes that invalidate saved references or resource bounds may make older
saves incompatible. The JSON is not encrypted or intended as anti-cheat protection.
