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
