# ADR 0012: Bounded custom map terrain

## Status

Accepted.

## Decision

Extend adventure map rows to a bounded 48×40 grid. Preserve existing uppercase
event symbols and support lowercase terrain definitions local to each map.
Each definition specifies walkability, a fallback color, optional atlas sprite
variants and optional random-encounter eligibility. Collision, arrival and save
validation share the same ordinary-terrain predicate. Render custom terrain from
its data, keeping the existing static terrain cache.

Ember Isle is a new start-map ID; existing maps, starter equipment, gameplay
services, and original city district walkable cells are retained. The district's
return portal replaces a formerly blocked tile, so existing exploration saves
on the prior map remain valid.

## Consequences

New terrain and larger maps are authored without adding campaign-specific rules
to the engine. Legacy maps require no new configuration. Map dimensions and
terrain definitions remain bounded to constrain rendering and validation costs.
Save format version 1 is unchanged; positions are validated against the loaded
map's current walkable terrain.


## Regional encounter levels

Walkable terrain may declare an integer `zone_level` to override its map's
default zone level. Battles use the player's destination tile level and existing
zone scaling for enemy stats and rewards. Event tiles retain the map zone level;
map-only packages continue to work without terrain overrides. Terrain variants
can share artwork while differing in level. City services retain the city's
map level, and encounter eligibility remains independent of level.


The campaign's character progression maximum is the single source of truth for
both map and terrain zone level validation (50 in the demo). Zone levels remain
fixed content settings, not dynamic party-level scaling. Other campaigns may
configure a different progression maximum; legacy campaigns without progression
retain the existing schema range of 1–999.


## Settlement icons and starter village

Overworld settlements use one portal tile each, with optional portal-specific
sprite IDs overriding the map theme. Their local maps remain independent of the
overworld representation. New games start inside level-one Fernbrook Village;
its south exit opens the island forest. Willowbrook City reuses the legacy
`village` map ID, and its portal retains the original coordinates. The new
village portal replaces a previously blocked tree tile, while the former city
footprint becomes ordinary traversable terrain. This preserves previously
valid version-1 save coordinates.
