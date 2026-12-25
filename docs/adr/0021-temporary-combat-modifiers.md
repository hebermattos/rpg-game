# ADR 0021: Temporary combat modifiers

## Context

Damage, healing and shield effects are instantaneous. Tactical skills need bounded temporary changes without mutating base attributes, equipment or persistent party data.

## Decision

Use an encounter-local BattleModifiers component keyed by actor slot and modifier type/stat. Skills declare buff/debuff effects with explicit target, stat, percent and rounds. Runtime and authoring validators verify compatible targets and required properties. The turn battle applies attack/defense modifiers to damage and healing modifiers to recovery. Explicit true damage ignores defense modifiers. The current full round, including the enemy phase, counts toward the duration; a repeated type/stat replaces its magnitude and timer. Other types/stats coexist. Clear effects on knockout or encounter reset. Presentation consumes modifier events and reads compact active-status summaries without modifying gameplay state.

## Consequences

The same rules work with different games and enemy counts, with at most six active modifier pairs per actor. No permanent stats or save formats change. Enemy active skill selection, damage-over-time, action skipping and ATB speed are outside this change.
