extends RefCounted
## Per-adventure notifications, emitted after successful state transitions.
## Subscribers observe state; they must not issue nested gameplay commands.

signal map_entered(previous_map: String, current_map: String)
signal interaction_changed(kind: String, opened: bool)
signal battle_started(enemy_ids: Array)
signal battle_finished(outcome: String)
signal balance_changed(previous_gold: int, current_gold: int)
