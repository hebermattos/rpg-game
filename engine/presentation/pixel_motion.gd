extends RefCounted
## Samples bounded, data-driven sprite poses without changing gameplay state.

var clips: Dictionary = {}
var walk_frames: Dictionary = {}
var effects: Dictionary = {}
var directional_sprites: Dictionary = {}
var transition_duration := 0.0

func setup(visuals: Dictionary) -> void:
	var animation: Dictionary = visuals.get("animation", {})
	clips = animation.get("clips", {}) if animation.get("enabled", true) else {}
	transition_duration = float(animation.get("transition_ms", 0)) / 1000.0 if animation.get("enabled", true) else 0.0
	walk_frames = animation.get("walk_frames", {})
	directional_sprites = animation.get("directional_sprites", {})
	effects = visuals.get("effects", {}) if animation.get("enabled", true) else {}

func duration(name: String) -> float:
	return float(clips.get(name, {}).get("duration_ms", 0)) / 1000.0

func pose(name: String, progress: float) -> Dictionary:
	var frames: Array = clips.get(name, {}).get("poses", [])
	if frames.is_empty():
		return {}
	return frames[mini(int(clampf(progress, 0.0, 1.0) * frames.size()), frames.size() - 1)]

func walk_sprite(base: String, progress: float) -> String:
	var frames: Array = walk_frames.get(base, [])
	if frames.is_empty():
		return base
	return frames[mini(int(clampf(progress, 0.0, 1.0) * frames.size()), frames.size() - 1)]


func effect_for(event: Dictionary) -> Dictionary:
	var id: String = effects.get("skills", {}).get(event.get("skill_id", ""), "")
	if id.is_empty():
		if event.actor == -1:
			id = effects.get("enemies", {}).get(event.get("appearance", ""), "")
		else:
			id = effects.get("attacks", {}).get(event.get("class_id", ""), "")
	return effects.get("definitions", {}).get(id, {})


func facing_sprite(base: String, direction: Vector2i) -> String:
	var directions: Dictionary = directional_sprites.get(base, {})
	if direction == Vector2i.UP:
		return directions.get("up", base)
	if direction.x != 0:
		return directions.get("right", base)
	return base

func idle_pose(seconds: float, offset: float = 0.0) -> Dictionary:
	var length := duration("idle")
	return pose("idle", fposmod(seconds + offset, length) / length) if length > 0.0 else {}
