extends RefCounted
## Party configuration validation and independent runtime roster state.

var config: Dictionary
var choices: Array[String] = []
var classes_by_id: Dictionary = {}

static func validate_config(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var attributes: Dictionary = {}
	var classes: Dictionary = {}
	if data.front_row_size > data.size:
		errors.append("Party: front row exceeds party size")
	for attribute: Dictionary in data.attributes:
		if attributes.has(attribute.id):
			errors.append("Party: duplicate attribute ID '%s'" % attribute.id)
		if attribute.minimum > attribute.maximum:
			errors.append("Party: invalid bounds for '%s'" % attribute.id)
		attributes[attribute.id] = attribute
	for job: Dictionary in data.classes:
		if classes.has(job.id):
			errors.append("Party: duplicate class ID '%s'" % job.id)
		classes[job.id] = job
		for id: String in attributes:
			if not job.attributes.has(id):
				errors.append("Party: class '%s' is missing attribute '%s'" % [job.id, id])
			else:
				var value: int = int(job.attributes[id])
				if value < attributes[id].minimum or value > attributes[id].maximum:
					errors.append("Party: class '%s' attribute '%s' is out of bounds" % [job.id, id])
		for id: String in job.attributes:
			if not attributes.has(id):
				errors.append("Party: class '%s' has unknown attribute '%s'" % [job.id, id])
		for id: String in job.get("growth", {}).keys() + job.get("periodic_growth", {}).keys():
			if not attributes.has(id):
				errors.append("Party: unknown growth attribute %s" % id)
		var skills: Dictionary = {}
		for skill: Dictionary in job.skills:
			if skills.has(skill.id):
				errors.append("Party: class '%s' has duplicate skill '%s'" % [job.id, skill.id])
			skills[skill.id] = true
			if skill.has("combat") and not attributes.has(skill.combat.attribute):
				errors.append("Party: skill '%s' has unknown combat attribute" % skill.id)
			var combat: Dictionary = skill.get("combat", {})
			if combat.get("kind", "") in ["buff", "debuff", "damage_over_time"] and not combat.has("effects"):
				errors.append("Party: temporary effect skill requires effects")
			for effect: Dictionary in combat.get("effects", []):
				if effect.type in ["buff", "debuff"]:
					if not effect.has("stat") or not effect.has("percent") or not effect.has("rounds") or effect.has("attribute") or effect.has("bonus") or effect.has("hits") or effect.has("multiplier") or effect.has("condition"):
						errors.append("Party: modifier requires stat, percent and rounds only")
					if (effect.type == "buff" and effect.target not in ["self", "all_allies"]) or (effect.type == "debuff" and effect.target not in ["enemy", "all_enemies"]):
						errors.append("Party: incompatible modifier target")
					continue
				if not effect.has("attribute") or not effect.has("bonus") or not attributes.has(effect.get("attribute", "")):
					errors.append("Party: missing or unknown effect attribute/bonus")
				if effect.type == "damage_over_time":
					if not effect.has("condition") or not effect.has("rounds") or effect.has("stat") or effect.has("percent") or effect.has("hits"):
						errors.append("Party: periodic damage requires condition, rounds and power formula")
					if effect.target not in ["enemy", "all_enemies"]:
						errors.append("Party: incompatible periodic damage target")
					continue
				if effect.has("stat") or effect.has("percent") or effect.has("rounds") or effect.has("condition"):
					errors.append("Party: unexpected temporary effect fields")
				if (effect.type in ["damage", "true_damage"]) != (effect.target == "enemy") or (effect.type == "revive") != (effect.target == "defeated_ally") or effect.target == "all_enemies":
					errors.append("Party: incompatible effect target")
	if data.default_classes.size() != int(data.size):
		errors.append("Party: default selection does not match party size")
	var seen: Dictionary = {}
	for id: String in data.default_classes:
		if not classes.has(id):
			errors.append("Party: unknown default class '%s'" % id)
		if not data.allow_duplicates and seen.has(id):
			errors.append("Party: duplicate default class '%s'" % id)
		seen[id] = true
	return errors

func setup(data: Dictionary) -> void:
	config = data.duplicate(true)
	choices.clear()
	classes_by_id.clear()
	for job: Dictionary in config.classes:
		classes_by_id[job.id] = job
	for id: String in config.default_classes:
		choices.append(id)

func select_class(slot: int, id: String) -> bool:
	if slot < 0 or slot >= choices.size() or not classes_by_id.has(id):
		return false
	if not config.allow_duplicates:
		for i in choices.size():
			if i != slot and choices[i] == id:
				return false
	choices[slot] = id
	return true

func snapshot() -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	var caps: Dictionary = {}
	for attribute: Dictionary in config.attributes:
		caps[attribute.id] = int(attribute.maximum)
	for i in choices.size():
		var job: Dictionary = classes_by_id[choices[i]]
		members.append({
			"id": "hero_%02d" % (i + 1),
			"class_id": job.id,
			"class_name": job.name,
			"row": "front" if i < int(config.front_row_size) else "back",
			"attributes": job.attributes.duplicate(true),
			"skills": job.skills.duplicate(true),
			"level": 1,
			"xp": 0,
			"starting_equipment": job.get("starting_equipment", {}).duplicate(true),
			"growth": job.get("growth", {}).duplicate(true),
			"periodic_growth": job.get("periodic_growth", {}).duplicate(true),
			"attribute_caps": caps.duplicate(true),
		})
	return members
