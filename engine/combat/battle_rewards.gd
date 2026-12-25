extends RefCounted
## Calculates combat rewards and progression independently of exploration and UI.

const Progression = preload("res://engine/party/progression.gd")
const PartyResources = preload("res://engine/party/party_resources.gd")

static func roll_gold(enemy: Dictionary, rng: RandomNumberGenerator) -> int:
	var base := int(enemy.reward_gold)
	var variance := int(enemy.get("reward_gold_variance", 0))
	return rng.randi_range(maxi(0, base - variance), mini(99999, base + variance))

static func collect(enemies: Array[Dictionary], rng: RandomNumberGenerator) -> Dictionary:
	var gold := 0
	var xp := 0
	for enemy: Dictionary in enemies:
		gold += roll_gold(enemy, rng)
		xp += int(enemy.get("reward_xp", 0))
	return {"gold": gold, "xp": xp}

static func award_party(members: Array[Dictionary], xp: int, config: Dictionary, equipment: RefCounted) -> Array[Dictionary]:
	var gains: Array[Dictionary] = []
	for member: Dictionary in members:
		var previous_xp := int(member.get("xp", 0))
		var levels := Progression.award(member, xp, config.get("progression", {}), config.vitality_attribute, int(config.hp_per_vitality), int(equipment.modifiers(member).get(config.vitality_attribute, 0)))
		if levels > 0 and config.has("mana"):
			var old_max := int(member.max_mp)
			member.max_mp = PartyResources.mana_max(member, config, equipment)
			member.mp = mini(int(member.max_mp), int(member.mp) + int(member.max_mp) - old_max)
		var gained_xp := int(member.get("xp", 0)) - previous_xp
		if gained_xp > 0 or levels > 0:
			gains.append({"name": member.class_name, "xp": gained_xp, "levels": levels, "level": member.level})
	return gains
