extends RefCounted
## Encounter-local modifiers. Actor IDs match combat presentation (negative enemy slots).
## Identical type/stat pairs replace rather than stack; different pairs coexist.

const STATS := ["attack", "defense", "healing"]
var active: Dictionary = {}

static func is_modifier(effect: Dictionary) -> bool:
	return effect.type in ["buff", "debuff"]

func apply(actor: int, effect: Dictionary) -> void:
	var effects: Dictionary = active.get(actor, {})
	var key := "%s:%s" % [effect.type, effect.stat]
	effects[key] = {"type": effect.type, "stat": effect.stat, "percent": int(effect.percent), "rounds": int(effect.rounds)}
	active[actor] = effects

func clear_actor(actor: int) -> void:
	active.erase(actor)

func clear() -> void:
	active.clear()

func end_round() -> void:
	for actor: int in active.keys():
		var effects: Dictionary = active[actor]
		for key: String in effects.keys():
			effects[key].rounds -= 1
			if effects[key].rounds <= 0:
				effects.erase(key)
		if effects.is_empty():
			active.erase(actor)

func factor(actor: int, stat: String) -> float:
	var percent := 0
	for effect: Dictionary in active.get(actor, {}).values():
		if effect.stat == stat:
			percent += int(effect.percent) * (1 if effect.type == "buff" else -1)
	return 1.0 + float(clampi(percent, -75, 75)) / 100.0

func damage(amount: int, source: int, target: int, ignore_defense: bool = false) -> int:
	var resistance := 1.0 if ignore_defense else 2.0 - factor(target, "defense")
	return maxi(1, roundi(amount * factor(source, "attack") * resistance))

func healing(amount: int, source: int) -> int:
	return maxi(1, roundi(amount * factor(source, "healing")))

func summary(actor: int, catalog: RefCounted) -> String:
	var parts := PackedStringArray()
	for effect: Dictionary in active.get(actor, {}).values():
		parts.append(catalog.text("modifier_short", [catalog.text("modifier_short_" + effect.stat), "+" if effect.type == "buff" else "-", effect.rounds]))
	return " ".join(parts)
