# ADR 0001: Godot and data-driven foundation

Status: Accepted

## Decision

Use Godot 4 and typed GDScript with the Compatibility renderer for mobile-focused 2D rendering. The initial development baseline is Godot 4.8 stable. Keep the reusable runtime under `engine/` and each independent game under `games/<id>/`, including its entry scene and manifest. The Godot project selects a game entry scene; engine scripts never select a specific campaign.

Use versioned JSON manifests with JSON Schema Draft 2020-12. Build-time validation uses the Python jsonschema library. The offline runtime implements a small explicitly supported schema subset; it is not a general-purpose JSON Schema implementation. Update both test suites whenever the subset changes. Use only bundled trusted schemas. Defaults are applied after validation. The runtime relies on Godot's JSON parser, which may accept extensions that strict authoring JSON rejects; CI uses Python's strict JSON parsing.

## Consequences

- No runtime backend, Python dependency or SQLite dependency.
- Compatibility rendering prioritizes broad device support. Actual Android performance has not yet been measured.
- New gameplay modules will register their configuration schema and implementation as they are introduced, rather than reserving inert or unimplemented toggles.
- Android export presets, signing and SDK builds are deferred until distribution work.
- Keep JSON files in export resource filters when Android exports are configured.
