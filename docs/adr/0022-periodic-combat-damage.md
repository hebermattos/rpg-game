# ADR 0022: Encounter-local damage over time

## Context

Instantaneous damage and temporary stat modifiers cannot express persistent damage such as venom, burns or bleeding. The engine must not hard-code game-specific condition identifiers.

## Decision

Extend the existing encounter-local modifier component with periodic records indexed by actor slot and package-defined condition ID. Skill effects snapshot their existing power formula at application. Optional enemy on-hit definitions snapshot a percentage of the scaled enemy attack after a damaging hit. A condition ticks once after the enemy phase, counting the application round, then expires by the same round clock as buffs and debuffs. Reapplication replaces the same condition; different IDs coexist. Periodic damage bypasses mitigation and shields. Clear all conditions when an actor is knocked out or the encounter resets. Resolve victory and defeat after the phase (defeat wins ties). Publish dedicated HP events without an additional attack launch; use the shared status summary and package-localizable labels.

## Consequences

No persistent data or save migration is required; the mechanic works across groups, enemy levels and alternate campaigns. A new condition needs no code change if it shares the same periodic damage semantics. Resistances, cleansing, and active enemy skill selection remain separate future features.
