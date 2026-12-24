# ADR 0002: Separate combat resolution from animation playback

Status: Accepted

## Context

Combat commands can resolve both a player action and an enemy response synchronously. Rendering directly from final state would skip intermediate damage and terminal battle animations.

## Decision

Combat exposes ordered, presentation-independent action events from each accepted command. The adventure view plays them through a bounded, data-driven animation timeline, with a separate HP snapshot. It retains the battle reference until playback finishes, including victory and defeat, and rejects new input during playback. Missing or disabled clips resolve instantly. Walking interpolation similarly leaves grid collision and encounter decisions in adventure state.

## Consequences

The rules remain deterministic and usable without rendering. Games can change poses and timings without altering mechanics, and headless tests can advance playback deterministically. Battle results and rewards are committed synchronously; the view delays only their presentation. The event contract currently covers the existing single-enemy attack and defend commands; future abilities can extend it as needed.
