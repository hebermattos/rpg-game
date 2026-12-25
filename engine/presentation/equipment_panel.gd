extends Control

const SkillDetails = preload("res://engine/presentation/skill_details.gd")
const ItemDetails = preload("res://engine/presentation/item_details.gd")

func setup(state: RefCounted, ui: RefCounted, index: int, action: Callable) -> void:
	var scroll := ScrollContainer.new()
	ui.place(scroll, "equipment_list")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var selector := OptionButton.new()
	for i in state.members.size():
		selector.add_item("%d. %s" % [i + 1, state.members[i].class_name])
	selector.select(index)
	selector.item_selected.connect(func(i: int) -> void: action.call("select", "", str(i)))
	list.add_child(selector)
	var member: Dictionary = state.members[index]
	var formation: Dictionary = state.config.get("formation", {})
	_label(list, ui.text("equipment_formation", [ui.text(member.get("row", "front"))]))
	for other in state.members.size():
		if state.members[other].get("row", "front") != member.get("row", "front"):
			_button(list, ui.text("equipment_swap", [state.members[other].class_name]), action.bind("formation", "", str(other)))
	var attributes: Dictionary = state.equipment.effective_attributes(member)
	for attribute: String in attributes:
		_label(list, "%s: %d -> %d" % [ItemDetails.attribute_label(ui, attribute), int(member.attributes[attribute]), int(attributes[attribute])])
	for slot: String in state.equipment.SLOTS:
		var current: String = member.equipment.get(slot, "")
		_label(list, "%s: %s" % [ItemDetails.term(ui, slot), state.equipment.catalog.get(current, {}).get("name", ui.text("equipment_empty"))])
		if not current.is_empty():
			_label(list, ItemDetails.describe(state.equipment.catalog[current], ui, formation))
			_button(list, ui.text("equipment_unequip"), action.bind("unequip", slot, ""))
		for id: String in state.equipment.inventory:
			var quantity := int(state.equipment.inventory[id])
			if quantity <= 0 or not state.equipment.can_equip(member, slot, id):
				continue
			var preview: Dictionary = state.equipment.comparison(member, slot, id)
			var item: Dictionary = state.equipment.catalog[id]
			var description := "%s x%d" % [item.name, quantity]
			for attribute: String in preview.delta:
				description += " | %s %+d" % [ItemDetails.attribute_label(ui, attribute), int(preview.delta[attribute])]
			_label(list, description)
			_label(list, ItemDetails.describe(item, ui, formation))
			_button(list, ui.text("equipment_equip"), action.bind("equip", slot, id))
	_label(list, ui.text("equipment_shared"))
	for id: String in state.equipment.inventory:
		if int(state.equipment.inventory[id]) > 0:
			_label(list, "%s x%d" % [state.equipment.catalog[id].name, int(state.equipment.inventory[id])])
			_label(list, ItemDetails.describe(state.equipment.catalog[id], ui, formation))
	_label(list, ui.text("party_all_skills"))
	for skill: Dictionary in member.get("skills", []):
		_label(list, "%s • %s" % [skill.name, ui.text("skill_level", [int(skill.get("required_level", 1))])])
		_label(list, SkillDetails.describe(skill, ui))
	var close := Button.new()
	close.text = ui.text("menu_back")
	ui.place(close, "equipment_back")
	ui.style_button(close)
	close.pressed.connect(action.bind("close", "", ""))
	add_child(close)

func _label(parent: Control, value: String) -> void:
	ItemDetails.add_label(parent, value)

func _button(parent: Control, value: String, action: Callable) -> void:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 42
	button.pressed.connect(action)
	parent.add_child(button)
