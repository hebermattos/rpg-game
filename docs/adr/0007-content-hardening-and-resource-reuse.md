# ADR 0007: Content hardening and resource reuse

## Status

Accepted.

## Context

The runtime and authoring tools previously accepted different JSON dialects.
Repeated schema parsing, regular expression compilation and sprite texture
construction also added avoidable work at validation and screen transitions.

## Decision

- Accept strict UTF-8 JSON with unique decoded object keys, well-formed Unicode
  (no NUL or unpaired surrogates), finite numbers within the safe integer
  magnitude (2^53 - 1), and a maximum nesting depth of 64. Keep the existing
  64 KiB per file, 512 KiB per package and 64-file limits.
- Reject invalid identifiers, including trailing newlines, and bound dynamic
  dictionaries using JSON Schema property limits and property-name constraints.
  Cap runtime structural validation at 64 errors and reuse compiled patterns
  within a validation pass.
- Cache the trusted packaged schema for the process lifetime. Restart the
  application after changing schemas during development.
- Create one sprite texture collection per running package, share it between
  views, and convert palette colors once. Keep visual data outside gameplay and
  restart snapshots. Treat loaded visual definitions as read-only.
- Substitute localized message arguments once, without treating inserted
  argument text as a template. Guard invalid combat turns and unusable skills.
- Disable persistent checkout credentials in both GitHub workflows.

## Consequences

The demo and alternate test packages require no content changes. Previously
accepted ambiguous or oversized content now fails validation. The strict
runtime scan is additional work during content loading; desktop functional
tests do not establish Android startup or memory-performance improvements.
The validation and texture caches are scoped to a trusted schema and one
game instance, respectively.

## Remaining audit items

- Dependency supply-chain integrity: independently verify and pin Godot binary
  and template checksums and review immutable action revisions before adopting
  them. The existing Android SDK checksum is retained.
- Measure cold startup, frame pacing and memory on representative Android
  hardware. No device performance claim follows from headless tests.
- Continue to treat bundled engine code and schemas as trusted; the loader is
  not a sandbox for executable third-party mods.
