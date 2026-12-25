extends RefCounted
## Data-driven region levels and scaling without mutating enemy templates.

## The campaign's character progression is the common upper limit for all zones.
## Legacy campaigns without progression retain the schema's supported range.
static func valid_level(data: Dictionary, value: Variant) -> bool:
	if not (value is int or value is float):
		return false
	var maximum := mini(999, int(data.get("progression", {}).get("max_level", 999)))
	return float(value) == floor(float(value)) and float(value) >= 1.0 and float(value) <= maximum

static func level_for(data: Dictionary, map_id: String, terrain: Dictionary = {}) -> int:
	if terrain.has("zone_level"):
		return int(terrain.zone_level)
	for zone: Dictionary in data.get("zones", []):
		if map_id in zone.maps:
			return int(zone.level)
	return 1

static func scaled_enemy(enemy: Dictionary, level: int, rates: Dictionary) -> Dictionary:
	var result := enemy.duplicate(true)
	level = maxi(1, level + int(enemy.get("level_offset", 0)))
	result.level = level
	var fields := {"hp":"enemy_hp", "attack":"enemy_attack", "defense":"enemy_defense", "reward_gold":"enemy_gold", "reward_gold_variance":"enemy_gold", "reward_xp":"enemy_xp"}
	for field: String in fields:
		if result.has(field):
			result[field] = roundi(float(result[field]) * (1.0 + (level - 1) * float(rates.get(fields[field], 0.0))))
	return result

static func stock(items: Dictionary, level: int, rules: Dictionary, configured: Array, automatic: bool) -> Array:
	var result: Array = []
	var candidates: Array = items.keys() if automatic else configured
	for id: String in candidates:
		if not items.has(id):
			continue
		var item: Dictionary = items[id]
		if rules.has("allowed_rarities") and item.rarity not in rules.allowed_rarities:
			continue
		if rules.get("restrict_by_zone_level", false) and int(item.required_level) > level:
			continue
		result.append(id)
	return result
