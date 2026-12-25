extends RefCounted
## Human-readable skill mechanics derived from the same rules the battle system executes.

const BattleModifiers = preload("res://engine/combat/battle_modifiers.gd")

static func unlock_status(skill: Dictionary, ui: RefCounted, member_level: int = 1) -> String:
	var required := int(skill.get("required_level", 1))
	return ui.text("skill_unlock", [required]) + " • " + ui.text("skill_unlocked" if member_level >= required else "skill_locked")

static func describe(skill: Dictionary, ui: RefCounted, attributes: Dictionary = {}, member_level: int = 1) -> String:
	var parts := PackedStringArray([unlock_status(skill, ui, member_level)])
	var combat: Dictionary = skill.get("combat", {})
	if combat.is_empty():
		parts.append(ui.text("skill_not_combat"))
		return "\n".join(parts)
	var cost: String
	if combat.has("mp_cost"):
		cost = ui.text("skill_cost_mp", [int(combat.mp_cost)])
	else:
		cost = ui.text("skill_cost_uses", [int(combat.uses)])
	parts.append(cost)
	var effects: Array = combat.get("effects", [])
	if effects.is_empty():
		effects = [{"type": combat.kind, "attribute": combat.attribute, "bonus": combat.bonus,
			"target": "lowest_hp_ally" if combat.kind == "heal" else "enemy"}]
	for effect: Dictionary in effects:
		if effect.type in ["buff", "debuff"]:
			parts.append(ui.text("skill_effect_" + effect.type, [ui.text("skill_target_" + effect.target), ui.text("modifier_stat_" + effect.stat), int(effect.percent), int(effect.rounds)]))
			continue
		var label: String = attributes.get(effect.attribute, ui.catalog.content_label("attribute." + effect.attribute + ".label", effect.attribute.capitalize()))
		var power := "%s + %d" % [label, int(effect.bonus)]
		if float(effect.get("multiplier", 1.0)) != 1.0:
			power = "(%s) × %s" % [power, str(effect.multiplier)]
		if effect.type == "damage_over_time":
			var condition: String = BattleModifiers.condition_label(effect.condition, ui.catalog)
			parts.append(ui.text("skill_effect_damage_over_time", [ui.text("skill_target_" + effect.target), condition, power, int(effect.rounds)]))
			continue
		var text: String = ui.text("skill_effect_" + effect.type, [ui.text("skill_target_" + effect.target), power])
		if int(effect.get("hits", 1)) > 1:
			text += " " + ui.text("skill_hits", [int(effect.hits)])
		parts.append(text)
	return "\n".join(parts)
