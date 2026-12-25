extends RefCounted
## Encounter-local modifiers and periodic damage conditions. Actor IDs match combat presentation (negative enemy slots).
## Identical type/stat pairs or condition IDs replace rather than stack.

const STATS := ["attack", "defense", "healing"]
var active: Dictionary = {}
var periodic: Dictionary = {}

static func is_modifier(effect: Dictionary) -> bool:
	return effect.type in ["buff", "debuff"]

func apply(actor: int, effect: Dictionary) -> void:
	var effects: Dictionary = active.get(actor, {})
	var key := "%s:%s" % [effect.type, effect.stat]
	effects[key] = {"type": effect.type, "stat": effect.stat, "percent": int(effect.percent), "rounds": int(effect.rounds)}
	active[actor] = effects

func has_condition(actor: int, condition: String) -> bool:
	return periodic.get(actor, {}).has(condition)

func clear_condition(actor: int, condition: String) -> void:
	var effects: Dictionary = periodic.get(actor, {})
	effects.erase(condition)
	if effects.is_empty():
		periodic.erase(actor)

func clear_actor(actor: int) -> void:
	active.erase(actor)
	periodic.erase(actor)

func clear() -> void:
	active.clear()
	periodic.clear()

func apply_periodic(actor: int, condition: String, amount: int, rounds: int) -> void:
	var effects: Dictionary = periodic.get(actor, {})
	effects[condition] = {"condition": condition, "damage": maxi(1, amount), "rounds": rounds}
	periodic[actor] = effects

## Snapshot pending ticks so clearing a defeated actor cannot invalidate iteration.
func periodic_ticks() -> Array[Dictionary]:
	var ticks: Array[Dictionary] = []
	for actor: int in periodic:
		for effect: Dictionary in periodic[actor].values():
			ticks.append({"actor": actor, "condition": effect.condition, "damage": effect.damage})
	return ticks

static func condition_label(condition: String, catalog: RefCounted) -> String:
	return catalog.content_label("term.condition." + condition, condition.replace("_", " ").capitalize())

func end_round() -> void:
	for actor: int in active.keys():
		var effects: Dictionary = active[actor]
		for key: String in effects.keys():
			effects[key].rounds -= 1
			if effects[key].rounds <= 0:
				effects.erase(key)
		if effects.is_empty():
			active.erase(actor)
	for actor: int in periodic.keys():
		var effects: Dictionary = periodic[actor]
		for condition: String in effects.keys():
			effects[condition].rounds -= 1
			if effects[condition].rounds <= 0:
				effects.erase(condition)
		if effects.is_empty():
			periodic.erase(actor)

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
	for effect: Dictionary in periodic.get(actor, {}).values():
		var label: String = catalog.content_label("term.condition_short." + effect.condition, effect.condition.left(3).to_upper())
		parts.append(catalog.text("periodic_short", [label, effect.rounds]))
	for effect: Dictionary in active.get(actor, {}).values():
		parts.append(catalog.text("modifier_short", [catalog.text("modifier_short_" + effect.stat), "+" if effect.type == "buff" else "-", effect.rounds]))
	return " ".join(parts)
