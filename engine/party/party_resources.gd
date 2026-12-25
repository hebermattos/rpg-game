extends RefCounted
## Shared equipment-derived resource limits.

static func health_max(member: Dictionary, config: Dictionary, equipment: RefCounted) -> int:
	return maxi(1, int(equipment.effective_attributes(member)[config.vitality_attribute]) * int(config.hp_per_vitality))

static func mana_max(member: Dictionary, config: Dictionary, equipment: RefCounted) -> int:
	var rule: Dictionary = config.mana
	return maxi(0, int(rule.base) + int(equipment.effective_attributes(member)[rule.attribute]) * int(rule.per_attribute) + (int(member.get("level", 1)) - 1) * int(rule.per_level) + int(equipment.modifiers(member).get("max_mp", 0)))

static func refresh_equipment(member: Dictionary, config: Dictionary, equipment: RefCounted) -> void:
	var old_hp := int(member.max_hp)
	var new_hp := health_max(member, config, equipment)
	member.max_hp = new_hp
	if int(member.hp) > 0:
		member.hp = clampi(int(member.hp) + new_hp - old_hp, 1, new_hp)
	if config.has("mana"):
		var old_mp := int(member.max_mp)
		member.max_mp = mana_max(member, config, equipment)
		member.mp = clampi(int(member.mp) + int(member.max_mp) - old_mp, 0, int(member.max_mp))
