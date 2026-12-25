extends RefCounted
## Seedable, data-driven random encounter selection.

var rng := RandomNumberGenerator.new()
var safe_steps_remaining := 0

func initialize(random_seed: int = -1) -> void:
	if random_seed == -1:
		rng.randomize()
	else:
		rng.seed = random_seed
	safe_steps_remaining = 0

func reset(table: Dictionary) -> void:
	safe_steps_remaining = int(table.get("safe_steps", 0))

## Legacy single-enemy selection.
func on_step(table: Dictionary) -> String:
	var group := group_on_step(table)
	return group[0] if not group.is_empty() else ""

## Returns a weighted formation eligible for the current zone.
func group_on_step(table: Dictionary, zone_level: int = 1) -> Array[String]:
	if table.is_empty():
		return []
	if safe_steps_remaining > 0:
		safe_steps_remaining -= 1
		return []
	var chance := int(table.chance_percent)
	if chance == 0 or rng.randi_range(1, 100) > chance:
		return []
	var total := 0
	for entry: Dictionary in table.pool:
		if zone_level >= int(entry.get("min_zone_level", 1)):
			total += int(entry.weight)
	if total <= 0:
		return []
	var selection := rng.randi_range(1, total)
	for entry: Dictionary in table.pool:
		if zone_level < int(entry.get("min_zone_level", 1)):
			continue
		selection -= int(entry.weight)
		if selection <= 0:
			var group: Array[String] = [entry.enemy]
			group.assign([entry.enemy] + entry.get("allies", []))
			return group
	return []
