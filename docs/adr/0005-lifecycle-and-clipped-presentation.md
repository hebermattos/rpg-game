# ADR 0005: Preserve gameplay state during platform suspension

Status: Accepted

## Context

The Android-first demo needs reliable pause/resume, comfortable controls and a camera without expanding the world or changing combat rules.

## Decision

The bootstrap owns application pause and focus-loss flags and pauses game views until both flags clear. Views cancel held input and hide open selection popups. The game stays in memory; no save-on-termination behavior is implied. The logical 640×360 view remains centered in expanded aspect-ratio space. Exploration uses a clipped 420×258 presentation viewport with clamped camera offsets calculated from the interpolated player location. Directional frames, idle poses and fade durations are optional content definitions. Combat feedback derives from the presentation HP delta, not a second damage calculation.

## Consequences

Pause and focus transitions do not advance gameplay or animations, existing maps and encounters are unchanged, and optional visual configuration still has a fallback. Idle redraw is throttled to eight ticks per second. Very small/portrait displays retain the landscape logical layout rather than a separate portrait UI; physical Android verification is still required. In-memory state is not preserved if the OS kills the process.
