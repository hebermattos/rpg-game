extends RefCounted
## Read-only equipment presentation shared by shops and inventory.

const BattleModifiers = preload("res://engine/combat/battle_modifiers.gd")
const UiSettings = preload("res://engine/presentation/ui_settings.gd")

static func term(ui: RefCounted, id: String) -> String:
	return ui.catalog.content_label("term." + id, id.replace("_", " ").capitalize())

static func attribute_label(ui: RefCounted, id: String) -> String:
	return ui.catalog.content_label("attribute." + id + ".label", term(ui, id))

static func describe(item: Dictionary, ui: UiSettings, formation: Dictionary) -> String:
	if item.is_empty():
		return ui.text("equipment_empty")
	if item.get("type", "") == "consumable":
		var effect: Dictionary = item.effect
		var detail: String
		if effect.type == "cleanse":
			detail = ui.text("item_effect_cleanse", [BattleModifiers.condition_label(effect.condition, ui.catalog)])
		else:
			detail = ui.text("item_effect_" + effect.type, [int(effect.amount)])
		return detail + "\n" + ui.text("equipment_prices", [int(item.price), int(item.sell_price)])
	var lines := PackedStringArray([
		ui.text("equipment_category", [term(ui, item.type), term(ui, item.subtype), term(ui, item.rarity)]),
		ui.text("equipment_requirements", [term(ui, item.slot), int(item.required_level)])
	])
	var classes := PackedStringArray()
	for class_id: String in item.allowed_classes:
		classes.append(ui.catalog.content_label("class." + class_id + ".name", class_id.capitalize()))
	lines.append(ui.text("equipment_classes", [", ".join(classes)]))
	if item.type == "weapon":
		var ranged: bool = item.subtype in formation.get("ranged_weapon_subtypes", [])
		lines.append(ui.text("equipment_weapon_use", [int(item.hands), ui.text("equipment_ranged" if ranged else "equipment_melee")]))
	var modifiers := PackedStringArray()
	for attribute: String in item.modifiers:
		modifiers.append("%s %+d" % [attribute_label(ui, attribute), int(item.modifiers[attribute])])
	lines.append(ui.text("equipment_modifiers", [", ".join(modifiers)]))
	lines.append(ui.text("equipment_prices", [int(item.price), int(item.sell_price)]))
	return "\n".join(lines)

static func add_label(parent: Control, value: String) -> void:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
