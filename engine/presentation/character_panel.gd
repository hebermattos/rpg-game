extends Control
## Read-only character pages and navigation; changes are delegated to AdventureState.

const Consumables = preload("res://engine/party/consumables.gd")
const SkillDetails = preload("res://engine/presentation/skill_details.gd")
const ItemDetails = preload("res://engine/presentation/item_details.gd")
const Progression = preload("res://engine/party/progression.gd")
const UiSettings = preload("res://engine/presentation/ui_settings.gd")

func setup(state: RefCounted, ui: UiSettings, index: int, page: String, action: Callable) -> void:
	var scroll := ScrollContainer.new()
	ui.place(scroll, "equipment_list")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	var member: Dictionary = state.members[index]
	ItemDetails.add_label(list, ui.text("party_menu_member", [index + 1, member.class_name]))
	match page:
		"menu":
			for key: String in ["character_sheet", "skills", "equipment_menu", "items"]:
				_button(list, ui, key, action.bind("page", "", key))
		"character_sheet":
			ItemDetails.add_label(list, ui.text("member_level", [int(member.level)]))
			var progression: Dictionary = state.config.get("progression", {})
			if not progression.is_empty():
				var xp := ui.text("max_level") if int(member.level) >= int(progression.max_level) else ui.text("member_xp", [int(member.xp), Progression.threshold(int(member.level) + 1, progression)])
				ItemDetails.add_label(list, xp)
			ItemDetails.add_label(list, ui.text("party_menu_hp", [int(member.hp), int(member.max_hp)]))
			if member.has("mp"):
				ItemDetails.add_label(list, ui.text("party_menu_mp", [int(member.mp), int(member.max_mp)]))
			ItemDetails.add_label(list, ui.text("equipment_formation", [ui.text(member.get("row", "front"))]))
			for other in state.members.size():
				if state.members[other].get("row", "front") != member.get("row", "front"):
					_button(list, ui, "equipment_swap", action.bind("formation", "", str(other)), [state.members[other].class_name])
			var attributes: Dictionary = state.equipment.effective_attributes(member)
			for attribute: String in attributes:
				ItemDetails.add_label(list, "%s: %d -> %d" % [ItemDetails.attribute_label(ui, attribute), int(member.attributes[attribute]), int(attributes[attribute])])
		"items":
			ItemDetails.add_label(list, ui.text("party_menu_hp", [int(member.hp), int(member.max_hp)]))
			if member.has("mp"):
				ItemDetails.add_label(list, ui.text("party_menu_mp", [int(member.mp), int(member.max_mp)]))
			var found := false
			for id: String in state.equipment.inventory:
				var item: Dictionary = state.equipment.catalog[id]
				if not Consumables.is_consumable(item) or int(state.equipment.inventory[id]) <= 0:
					continue
				found = true
				ItemDetails.add_label(list, "%s x%d" % [item.name, int(state.equipment.inventory[id])])
				ItemDetails.add_label(list, ItemDetails.describe(item, ui, {}))
				var button := Button.new()
				button.text = ui.text("item_use")
				button.custom_minimum_size.y = 42
				button.disabled = not Consumables.can_use(item, member)
				ui.style_button(button)
				button.pressed.connect(action.bind("use_item", "", id))
				list.add_child(button)
			if not found:
				ItemDetails.add_label(list, ui.text("items_empty"))
		"skills":
			ItemDetails.add_label(list, ui.text("party_all_skills"))
			for skill: Dictionary in member.get("skills", []):
				var locked := int(member.level) < int(skill.get("required_level", 1))
				var entry := VBoxContainer.new()
				entry.add_theme_constant_override("separation", 2)
				if locked:
					entry.modulate = Color(1.0, 1.0, 1.0, 0.5)
				list.add_child(entry)
				var heading := Label.new()
				heading.text = skill.name
				heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				heading.add_theme_color_override("font_color", ui.color("accent"))
				entry.add_child(heading)
				ItemDetails.add_label(entry, SkillDetails.describe(skill, ui, {}, int(member.level)))
	var close := Button.new()
	close.text = ui.text("menu_back")
	ui.place(close, "equipment_back")
	ui.style_button(close)
	close.pressed.connect(action.bind("close", "", ""))
	add_child(close)

func _button(parent: Control, ui: UiSettings, key: String, action: Callable, args: Array = []) -> void:
	var button := Button.new()
	button.text = ui.text(key, args)
	button.custom_minimum_size.y = 42
	ui.style_button(button)
	button.pressed.connect(action)
	parent.add_child(button)
