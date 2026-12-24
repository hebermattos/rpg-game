# ADR 0004: Resolve package-relative JSON references

Status: Accepted

## Context

The demo grew into a large single JSON manifest containing unrelated gameplay, map and graphics definitions. Maintaining the configuration requires independent files without introducing game-specific logic into the loader.

## Decision

Allow an exact single-key object, `{"$file": "path/to/content.json"}`, to refer to JSON values inside the root manifest's directory. Resolve the references before validating the existing v1 aggregate schema and semantic constraints. Use the same contract in runtime and authoring validators. Reject absolute paths, traversal, symlink references, duplicate or circular references, and excessive file count, byte size or nesting. Keep export rules inclusive of nested game JSON resources.

## Consequences

The game can be organized into independently editable domains without changing the runtime module contract or schema version. Inline packages remain valid. Each reference is used once per load; shared repeated includes, arbitrary merge operations and external URLs are intentionally unsupported. Validation errors for expanded data refer to aggregate schema paths; file-read and reference errors identify the source file.
