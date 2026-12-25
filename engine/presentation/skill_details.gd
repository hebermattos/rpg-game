extends RefCounted
## Human-readable skill mechanics derived from the same rules the battle system executes.

static func describe(skill: Dictionary, ui: RefCounted, attributes: Dictionary = {}) -> String:
	var combat: Dictionary = skill.get("combat", {})
	if combat.is_empty():
		return ui.text("skill_not_combat")
	var cost: String
	if combat.has("mp_cost"):
		cost = ui.text("skill_cost_mp", [int(combat.mp_cost)])
	else:
		cost = ui.text("skill_cost_uses", [int(combat.uses)])
	var parts := PackedStringArray([cost])
	var effects: Array = combat.get("effects", [])
	if effects.is_empty():
		effects = [{"type": combat.kind, "attribute": combat.attribute, "bonus": combat.bonus,
			"target": "lowest_hp_ally" if combat.kind == "heal" else "enemy"}]
	for effect: Dictionary in effects:
		var label: String = attributes.get(effect.attribute, ui.catalog.content_label("attribute." + effect.attribute + ".label", effect.attribute.capitalize()))
		var power := "%s + %d" % [label, int(effect.bonus)]
		if float(effect.get("multiplier", 1.0)) != 1.0:
			power = "(%s) × %s" % [power, str(effect.multiplier)]
		var text: String = ui.text("skill_effect_" + effect.type, [ui.text("skill_target_" + effect.target), power])
		if int(effect.get("hits", 1)) > 1:
			text += " " + ui.text("skill_hits", [int(effect.hits)])
		parts.append(text)
	return "\n".join(parts)
