# ADR 0026: Scoped area visuals

## Status

Accepted.

## Context

A growing world must not add every sign, NPC, decorative tile or region theme
to the shared atlas. The engine previously loaded all sprite textures at
startup, with a 512-pattern shared catalog limit.

## Decision

Maps may declare an optional `art` catalog with an independent palette,
16×16 sprites, optional sprite groups and optional themes. Independent map
packages resolve art files with the existing safe relative-reference system.
The existing 512-pattern limit, eight-group limit, palette validation and
schema checks apply separately to each catalog and area budget.

Shared sprite and theme IDs cannot be overridden. Local IDs are scoped to
one area and can be reused in another. Validate local pixels and references
against the combined shared/local namespace in both runtime and authoring
validation; validate local theme references before rendering. The active
map's local textures are created on entry and released on exit. The map
repository may cache bounded inactive data definitions, not their textures.
The shared atlas and animation bindings remain compatible and resident.

The demo's existing potion shop sign is moved from the shared catalog to
the city map's local art without changing pixels or palette colors. No new
game locations are introduced. Runtime tests exercise 768 local patterns
across 128 independently loaded map packages.

## Consequences

World art scales with map packages, rather than the shared atlas limit;
unique shared combat/hero art still requires appropriate shared-catalog
scaling in future. Local art is loaded with its map, not via arbitrary asset
paths. Asset dimensions, package budgets and texture cache bounds remain.
Android loading time and memory require device profiling.
