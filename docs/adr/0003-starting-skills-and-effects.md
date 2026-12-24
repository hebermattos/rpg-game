# ADR 0003: Configure starting abilities independently of visual effects

Status: Accepted

## Context

Classes already expose skill identifiers, but only basic combat commands were playable. Class-specific graphics should not introduce game-specific behavior into the engine.

## Decision

A skill may declare a bounded combat definition (damage or healing, source attribute, flat bonus and per-encounter uses). The existing command resolver checks ownership and availability, applies the result and emits ordered events with stable class and skill identifiers. Healing selects the lowest-health living ally by HP fraction; it cannot revive. The renderer resolves effect identifiers separately from these rules, using optional class, skill and enemy appearance mappings in the visual pack. Effects use cached sprite frames and projectile, impact or aura playback.

## Consequences

The original attack and defend commands remain compatible, and games without active skills or effects still work. This intentionally does not introduce mana, equipment, manual target selection or persistent skill progression; those can be added independently when needed. The demo's starting charges and balance are provisional.
