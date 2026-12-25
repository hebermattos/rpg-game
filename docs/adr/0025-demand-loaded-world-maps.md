# ADR 0025: Demand-loaded world maps

## Status

Accepted. The subsequent art and persistence work is specified in ADRs 0026 and 0027.

## Context

Last Adventure is expected to grow into many cities, buildings, shops and
NPCs. The existing root manifest resolves all maps before startup, has a
32-map schema limit, and shares the package-reader's file and byte budgets.
Reorganizing sprite catalogs alone cannot address this growth.

## Decision

Introduce an optional package-relative `adventure.map_directory` containing
independent `<map_id>/map.json` entries. The directory name and map ID must
match the safe stable identifier grammar. Each map package can use bounded
local JSON references and has a separate file, byte and nesting budget.
No globally growing map index or directory enumeration is used at runtime.
Keep inline maps for compatibility; new campaigns may use only external maps.
The demo enables the new `areas` directory; its original eight maps remain
inline, with unchanged IDs and save format.

Each external area declares `zone_level` and owns its events, NPCs, shops and
map-local translations. Existing global enemy and item definitions are shared.
Map-local references and semantics are validated before the map enters the
cache. The authoring validator checks every authored map and every destination
including links between inline and external maps. At runtime, transition
destinations are validated before updating the current map or position.
Unsafe IDs, symlink paths, invalid JSON, mismatched IDs and invalid local
definitions are rejected. A missing destination does not consume movement
or encounter RNG. Legacy inline maps and save locations remain compatible.

The repository retains at most four externally loaded map definitions in
an LRU cache; the active area is pinned independently. NPC processing remains
limited to the active map. Displaying portal labels can perform bounded
destination lookups. Save restoration resolves only the saved location and
maps referenced by fixed-encounter records, rather than enumerating the world.

## Consequences and follow-up

World map count is no longer limited by the root JSON or schema; disk space,
build distribution, offline validation cost and per-map complexity remain
practical constraints. All existing security limits remain in force per
content unit. Large cities should be connected districts and interiors.
A regression fixture exceeds the former 32-map, 64-file and 512-KiB limits.

This changes map storage, not all world storage. Shared visual, equipment,
consumable and enemy catalogs still have bounded definitions and are loaded
at startup. Scale unique content through independent ID-addressed catalogs,
bounded caches and scoped texture loading before approaching those limits.
Permanent progress, including fixed encounter completion, is still stored
in one versioned bounded save file; before large persistent worlds, adopt
partitioned transactional storage with verified migrations and recovery.
Do not increase global limits to compensate for either constraint.
