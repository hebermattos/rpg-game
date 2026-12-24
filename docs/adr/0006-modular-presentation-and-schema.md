# ADR 0006: Modular presentation, localization and schemas

Status: Accepted

## Context

The original adventure view combined map rendering, battle drawing, actions and hard-coded UI settings. Extending it would increase coupling and redraw work. A single schema also grew large as modules expanded.

## Decision

Compose independent map, battle and contextual action views around the existing adventure coordinator. Cache terrain and battlefield draw commands independently from dynamic actor poses. Use a validated presentation package with configurable colors, font sizes, optional system font family, bounded layout rectangles and metrics. Resolve UI messages through a pure text catalog with stable keys and validated positional placeholders, with English defaults and per-game locale overrides. Keep the existing game content and rules unchanged.

Split the root schema using standard local JSON Schema references to domain files. The trusted schema reader resolves this bounded subset before applying the existing runtime validator; authoring validation resolves the same graph. Remote, circular and repeated references remain unsupported.

## Consequences

Game packs can provide distinct interface settings and locale text without engine edits, while inline legacy configurations still work. Font availability varies by platform, and the logical landscape canvas and intrinsic sprite geometry remain fixed. Locale selection is a package setting, not a new in-game option. The test-only reuse fixture verifies independent classes, attributes, maps, enemy IDs, visual settings and messages. Export rules include nested schemas, defaults and text catalogs.
