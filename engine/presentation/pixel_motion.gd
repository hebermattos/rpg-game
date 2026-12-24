extends RefCounted
## Samples bounded, data-driven sprite poses without changing gameplay state.

var clips: Dictionary = {}
var walk_frames: Dictionary = {}
var effects: Dictionary = {}

func setup(visuals: Dictionary) -> void:
	var animation: Dictionary = visuals.get("animation", {})
	clips = animation.get("clips", {}) if animation.get("enabled", true) else {}
	walk_frames = animation.get("walk_frames", {})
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
