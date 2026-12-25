# ADR 0011: Fullscreen exploration and party overview

## Status

Accepted.

## Decision

Keep the centered logical canvas for contextual screens. In exploration, let the
map renderer occupy the viewport independently, positioning transparent directional
and menu controls relative to the viewport edges. Preserve map coordinate logic;
only the rendered tile size changes, with a configurable bounded cover zoom.
Rebuild cached terrain only when the map, encounter state or effective zoom changes.

Provide a separate read-only party overview component with per-member navigation to
the existing equipment interface and actions for saving, returning to the title and
resuming exploration. The adventure coordinator owns modal navigation and cancels
movement while the menu is open. Keep full-screen behavior and overlay styling in
the presentation configuration, with an opt-out for existing inset-map packages.

## Consequences

The exploration view no longer consumes space for a fixed party sidebar. Small
rooms can retain margins to avoid excessive magnification. Contextual screens retain
their existing layout and save restrictions; viewport changes do not modify the
gameplay state or save format.
