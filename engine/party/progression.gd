extends RefCounted
## Optional cumulative XP and class-based attribute progression.

static func threshold(level: int, rules: Dictionary) -> int:
	return int(rules.xp_factor) * (level - 1) * (level - 1)

static func award(member: Dictionary, amount: int, rules: Dictionary, vitality: String, hp_factor: int, vitality_bonus: int = 0) -> int:
	if rules.is_empty() or int(member.hp) <= 0 or amount <= 0:
		return 0
	var maximum := int(rules.max_level)
	member.xp = mini(int(member.get("xp", 0)) + amount, threshold(maximum, rules))
	var gained := 0
	while int(member.level) < maximum and int(member.xp) >= threshold(int(member.level) + 1, rules):
		member.level = int(member.level) + 1
		gained += 1
		for id: String in member.get("growth", {}):
			var cap := int(member.get("attribute_caps", {}).get(id, 999))
			member.attributes[id] = mini(cap, int(member.attributes[id]) + int(member.growth[id]))
		for id: String in member.get("periodic_growth", {}):
			var rule: Dictionary = member.periodic_growth[id]
			if (int(member.level) - 1) % int(rule.interval) == 0:
				var cap := int(member.get("attribute_caps", {}).get(id, 999))
				member.attributes[id] = mini(cap, int(member.attributes[id]) + int(rule.amount))
		var old_hp := int(member.max_hp)
		member.max_hp = maxi(1, maxi(0, int(member.attributes[vitality]) + vitality_bonus) * hp_factor)
		member.hp = clampi(int(member.hp) + int(member.max_hp) - old_hp, 1, int(member.max_hp))
	return gained
