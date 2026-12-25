# ADR 0015: Centered NPC dialogue

## Decision

Use a dedicated presentation component for roaming NPC speech, merchant
greetings and healer treatment choices. Keep the current map visible during
dialogue, pause movement and patrols, and require explicit UI choices for merchant and healer interactions. Simple NPC
speech has no button: a fresh key press or tap anywhere dismisses it without
passing the input through to exploration. Choices support keyboard focus.
Configure dialogue colors, font size and layout through presentation settings.

## Consequences

The adventure model owns dialogue state and enforces interaction boundaries;
the renderer does not decide game rules. Existing merchant inventory and
combat screens retain their previous layouts. The Fernbrook healer now uses
a separate map reached by a reversible portal in the existing cottage.
