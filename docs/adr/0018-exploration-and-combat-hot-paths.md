# ADR 0018: Separate map validation and reduce repeated gameplay work

## Status

Accepted.

## Context

Exploration, roaming NPCs, map validation and grouped combat are now exercised
by the demo and alternate game packages. Ordinary movement was rebuilding
presentation state even when no screen changed. Each NPC tested occupancy
through repeated scans, and every attack recalculated equipment attributes
for each attribute or effect.

## Decision

- Keep semantic adventure validation in a stateless validator and shared
  terrain rules in a stateless map-rules module. Preserve the public model
  entry points and JSON contract. Use one transition path for portals and
  edge exits.
- Update location labels and the dynamic map for ordinary exploration steps.
  Retain full refreshes for transitions, combat, dialogs and menus.
- Build a transient occupancy index at each NPC tick and update it as actors
  move. This preserves deterministic sequential movement, handles externally
  repositioned actors, and avoids a long-lived cache that could become stale.
- Evaluate equipped attributes once per player attack or skill action.
  Reuse weighted living targets within an enemy turn, rebuilding after a
  knockout, and evaluate each targeted hero's defense once per enemy turn.
  Do not cache attributes across turns, inventory changes or encounters.

## Consequences

The runtime model remains independent of Godot UI nodes. Existing content,
save format, combat ordering, random seeds and presentation behavior are
unchanged. NPC collision membership checks are expected constant time
instead of scanning the actor list per candidate (the tick is now linear
in actor count for a bounded number of directions). Tests verify lightweight
movement refreshes and combat calculation counts. These are operation-count
improvements, not measured Android FPS or battery gains. Use the existing
Android profiling procedure before claiming device performance improvements.
