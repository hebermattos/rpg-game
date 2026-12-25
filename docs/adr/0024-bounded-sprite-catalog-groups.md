# ADR 0024: Bounded sprite catalog groups

## Status

Accepted.

## Context

The demo reached 62 JSON files out of the 64-file package limit. Its main
sprite file reached 64,003 bytes out of the 65,536-byte per-file limit.
Adding new content was becoming difficult despite ample aggregate capacity.

## Decision

Keep the existing required `visuals.sprites` dictionary and allow up to eight
optional `visuals.sprite_groups` dictionaries. Each follows the same schema
as the primary dictionary and may use the existing package-relative reference
syntax. After structural validation, the runtime flattens all dictionaries
into a single sprite catalog. The authoring validator checks the same combined
namespace. Reject duplicate IDs and enforce the existing 512-sprite total
limit across all groups; palette validation and cross-reference validation
apply to the combined catalog. Legacy inline packages remain supported.

Group the demo art by scenery/NPCs, heroes, enemies, and combat effects.
Consolidate single-tile JSON files into the scenery catalog. Keep all sprite
IDs, original pixels, themes, animation mappings and gameplay definitions
unchanged. Retain the existing JSON file, aggregate, depth and reference
security limits. Do not introduce general-purpose merging or includes.

## Consequences

Authors can extend each catalog independently within the existing limits.
The renderer still receives a single dictionary and retains the same texture
cache behavior. The additional group structure is normalized once during
package loading; it is not a gameplay or save-format change. Both validators
and regression tests must preserve the shared catalog rules.
