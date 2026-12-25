# ADR 0019: Separate session services, input and enemy targeting

## Status

Accepted.

## Context

Adventure state combined map transitions, a wallet, commerce, treatment and
equipment resource formulas. The exploration view also implemented touch
button creation, repeat timing, layout and sidebar drawing. Turn combat
owned both damage resolution and the choice of enemy targets.

## Decision

- `AdventureServices` owns session-local gold and service interactions.
  It receives the party, equipment service, configuration and text catalog,
  but never a map or UI node. Adventure state retains gameplay guards and
  compatibility accessors; saved data and JSON content contracts stay the same.
- `PartyResources` calculates equipment-derived limits for both inventory
  changes and purchases.
- `AdventureEvents` is a per-adventure, typed signal contract for map entry,
  interactions, battle lifecycle and balance changes. Events are synchronous
  notifications emitted after successful commands; subscribers must not
  issue nested commands. Setup and save restoration do not replay past
  events. No global bus or singleton is required.
- `ExplorationControls` owns touch controls, anchoring and repeat timing and
  exposes movement, action and menu signals. The view subscribes to domain
  events to cancel held movement on transitions and interactions. Full
  presentation refresh remains command-driven to preserve battle animations.
  `AdventureRoster` owns sidebar drawing.
- `EnemyTargeting` encapsulates the existing deterministic, formation-weighted
  selection policy independently of damage. The current policy and JSON
  formation settings remain unchanged. New policies can be implemented
  separately when game requirements justify them; no new enemy behaviors
  or schema options are introduced yet.

## Consequences

Smaller responsibilities can be exercised independently. Existing game
packages, save data, UI layouts, combat rewards and deterministic targeting
continue to work. Public compatibility accessors remain available while
consumers migrate to the narrower modules. The local benchmark measures
CPU simulation and observed Godot static heap, not Android rendering,
device PSS, battery consumption or responsiveness.
