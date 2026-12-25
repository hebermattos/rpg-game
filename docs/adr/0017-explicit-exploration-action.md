# ADR 0017: Explicit exploration action

## Decision

Separate movement from adjacent NPC interaction. The adventure model exposes
an interaction command taking the facing direction. It only opens roaming NPC
dialogue, shop greeting or healer treatment, and never changes party position
or rolls an encounter. Moving into any such actor/tile is blocked.

The presentation maps the bottom-left touchscreen Action button and keyboard
E, Enter and Space to the same command. The action is unavailable during
other modal flows. The button is localized and positioned by presentation
configuration; the existing D-pad, menus and dialogue components are reused.

## Consequences

Players deliberately initiate NPC conversations instead of opening them by
collision, including when holding a movement control. Portals and monsters
retain their movement-driven behavior. Future interactions may extend the
same model command without adding another movement rule or touch control.
