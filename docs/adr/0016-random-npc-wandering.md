# ADR 0016: Random NPC wandering

## Decision

New moving NPC definitions specify a map-local spawn coordinate instead of a
fixed route. At each existing NPC timer tick, a wanderer selects uniformly
from the free orthogonal neighbors that are ordinary walkable terrain.
Doors, service and encounter tiles, player spawn tiles, blocked cells and
edge exits are excluded. Occupied cells are recalculated after each movement
so NPCs cannot overlap the party or one another. An NPC with no free neighbor
waits. The movement RNG is independent of combat encounter and reward RNGs.

A map entry or restored game initializes actor positions. When the party is
on a configured NPC spawn, a bounded search selects a reachable free position;
if the component is full the NPC retries after space becomes available.
Legacy route definitions continue to work for other packages.

## Consequences

The two Fernbrook villagers now wander through their connected available map
area rather than following short patrol routes. Spawn coordinates, dialogue,
sprites and movement interval remain content-defined. Existing interaction
and animation paths are reused; no navigation service or external dependency
is needed. NPC movement remains paused during dialogue, menus and combat.
