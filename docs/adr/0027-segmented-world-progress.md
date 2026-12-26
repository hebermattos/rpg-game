# ADR 0027: Segmented world progress

## Status

Accepted; extends ADR 0020.

## Context

Defeated fixed encounters were stored in a single version-1 JSON save alongside
party data. A large world could exceed the 64 KiB save limit. Loading the whole
encounter list into runtime memory also scaled with completed content.

## Decision

Keep the package-scoped filename and primary/backup generation semantics.
Version 2 saves replace the global defeated list with a SHA-256 world-root
pointer. The adjacent `.world/` directory holds immutable map-scoped record
leaves and a radix tree of hash-indexed branches. A leaf stores up to 32
unique fixed encounter coordinates for its map, matching the map schema.
Hash-prefix branches have at most 16 children and depth at most 64. Validate
hashes, branch routing, node shape, map IDs and fixed encounter coordinates;
reject missing or corrupt references. A value cannot select a filesystem
path outside its save directory.

A save builds a copy-on-write batch of changed map leaves and their affected
index ancestors, writes two independently stored copies of each immutable
object using temporary files and renames, and validates the complete new
generation. Only then does it rotate a fully valid previous header to `.bak`
and atomically publish the new primary header. A read may fall back to a
valid node mirror; if an entire generation is invalid it tries the previous
verified generation. No unreferenced object is treated as committed progress.
The live session adopts the new root only after successful header publication.
Before saving, state is held in dirty map records and a four-entry read cache;
ordinary travel and fixed-encounter checks use map-addressed records. Failed
arrival or unavailable progress is not interpreted as an empty record.

Version-1 saves remain readable, validate their legacy encounter keys and
are migrated at the next successful explicit checkpoint. The exact original
header is retained as a backup when valid. The version-2 header is not
downgrade-compatible. Save files are local to one slot; copy the primary,
backup and entire object directory together. This is not cloud backup,
encryption or protection from deliberate save modification.

## Consequences

The world progress can exceed the former single-file bound without loading a
growing world index into the live session. Save headers and every individual
object remain bounded. Complete integrity/semantic verification traverses
committed progress with bounded caches and costs I/O proportional to the saved
progress, not the authored world. The unsaved dirty set grows with changes
since the last explicit save. Repeated unchanged saves reuse existing objects.

Obsolete and interrupted checkpoint objects were initially retained.
[ADR 0028](0028-safe-world-object-maintenance.md) adds safe,
reachability-based maintenance after successful checkpoints.
Mirrors protect a single damaged copy, not loss of both copies or the device.
The engine's file flush/rename behavior is not a claim of hardware-level
power-loss durability. Future persistent quests, NPCs and other map state
require explicit versions and validation of map records. The existing save
mechanism handles the current fixed-encounter progress; no new gameplay state
is added by this ADR.
