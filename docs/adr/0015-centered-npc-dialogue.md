# ADR 0015: Centered NPC dialogue

## Decision

Use a dedicated presentation component for roaming NPC speech, merchant
greetings and healer treatment choices. Keep the current map visible during
dialogue, pause movement and patrols, and use explicit UI choices to dismiss or
continue the interaction. Simple NPC speech requires no conversational answer.
Configure dialogue colors, font size and layout through presentation settings.

## Consequences

The adventure model owns dialogue state and enforces interaction boundaries;
the renderer does not decide game rules. Existing merchant inventory and
combat screens retain their previous layouts. The Fernbrook healer now uses
a separate map reached by a reversible portal in the existing cottage.
