extends RefCounted
## Package-defined language options and display-only translations. IDs and rules never change.

static func supports(presentation: Dictionary, locale: String) -> bool:
	return locale == "en" or presentation.get("locales", {}).has(locale)

static func _field(fields: Dictionary, prefix: String, record: Dictionary, key: String) -> void:
	if record.has(key):
		fields[prefix + "." + key] = [record, key]

static func fields_for(game: Dictionary) -> Dictionary:
	var fields := {}
	var modules: Dictionary = game.get("modules", {})
	var party: Dictionary = modules.get("party", {})
	for attribute: Dictionary in party.get("attributes", []):
		_field(fields, "attribute." + attribute.id, attribute, "label")
	for job: Dictionary in party.get("classes", []):
		_field(fields, "class." + job.id, job, "name")
		_field(fields, "class." + job.id, job, "role")
		for skill: Dictionary in job.skills:
			_field(fields, "skill." + job.id + "." + skill.id, skill, "name")
	var adventure: Dictionary = modules.get("adventure", {})
	for enemy: Dictionary in adventure.get("enemies", []):
		_field(fields, "enemy." + enemy.id, enemy, "name")
	for area: Dictionary in adventure.get("maps", []):
		fields.merge(map_fields(area))
	for group: Array in adventure.get("equipment_catalogs", []):
		for item: Dictionary in group:
			_field(fields, "item." + item.id, item, "name")
	for item: Dictionary in adventure.get("consumables", []):
		_field(fields, "item." + item.id, item, "name")
	return fields

static func map_fields(area: Dictionary) -> Dictionary:
	var fields := {}
	_field(fields, "map." + area.id, area, "name")
	for npc: Dictionary in area.get("npcs", []):
		var prefix := "npc.%s.%s" % [area.id, npc.id]
		_field(fields, prefix, npc, "name")
		_field(fields, prefix, npc, "dialogue")
	for shop: Dictionary in area.get("shops", []):
		var prefix := "shop.%s.%d.%d" % [area.id, int(shop.x), int(shop.y)]
		_field(fields, prefix, shop, "name")
		_field(fields, prefix, shop, "greeting")
	return fields

static func validate_map(area: Dictionary, languages: Array) -> Array[String]:
	var errors: Array[String] = []
	var fields := map_fields(area)
	for locale: String in area.get("translations", {}):
		if locale not in languages:
			errors.append("Presentation: unavailable map locale '%s'" % locale)
		for key: String in area.translations[locale]:
			if not fields.has(key):
				errors.append("Presentation: unknown map text '%s'" % key)
	return errors

static func localize_map(area: Dictionary, locale: String) -> void:
	var translations: Dictionary = area.get("translations", {}).get(locale, {})
	var fields := map_fields(area)
	for key: String in translations:
		if fields.has(key):
			var field: Array = fields[key]
			field[0][field[1]] = translations[key]

static func apply(game: Dictionary, locale: String, include_visuals: bool = true) -> Dictionary:
	var source := game
	# Save validation/restoration needs gameplay and localized text only, not
	# the sprite atlas. Remove visuals before the deep copy, not afterwards.
	if not include_visuals and game.get("modules", {}).has("adventure"):
		source = game.duplicate()
		source.modules = game.modules.duplicate()
		source.modules.adventure = game.modules.adventure.duplicate()
		source.modules.adventure.erase("visuals")
	var result := source.duplicate(true)
	var presentation: Dictionary = result.modules.get("presentation", {})
	if not supports(presentation, locale):
		return result
	presentation.locale = locale
	result.modules.presentation = presentation
	var fields := fields_for(result)
	for key: String in presentation.get("content_locales", {}).get(locale, {}):
		if fields.has(key):
			var field: Array = fields[key]
			field[0][field[1]] = presentation.content_locales[locale][key]
	for area: Dictionary in result.modules.get("adventure", {}).get("maps", []):
		localize_map(area, locale)
	return result

static func validate(game: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var presentation: Dictionary = game.get("modules", {}).get("presentation", {})
	var fields := fields_for(game)
	var languages: Array = ["en"] + presentation.get("locales", {}).keys()
	for area: Dictionary in game.get("modules", {}).get("adventure", {}).get("maps", []):
		errors.append_array(validate_map(area, languages))
	for locale: String in presentation.get("language_choices", {}):
		if not supports(presentation, locale):
			errors.append("Presentation: unavailable language choice '%s'" % locale)
	for locale: String in presentation.get("content_locales", {}):
		if not supports(presentation, locale):
			errors.append("Presentation: unavailable content locale '%s'" % locale)
		for key: String in presentation.content_locales[locale]:
			if not fields.has(key) and not key.begins_with("term."):
				errors.append("Presentation: unknown content text '%s'" % key)
	return errors
