extends Control
## Builds the existing battle, clinic and defeat actions independently of exploration.

const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const SkillDetails = preload("res://engine/presentation/skill_details.gd")
const ItemDetails = preload("res://engine/presentation/item_details.gd")
const AdventureState = preload("res://engine/adventure/adventure_state.gd")
var ui: UiSettings

func setup(state: AdventureState, settings: UiSettings, combat: Callable, heal: Callable, close_healer: Callable, restart: Callable, shop_action: Callable = Callable(), title_action: Callable = Callable()) -> void:
	ui = settings
	if state.game_over:
		_button(ui.text("restart_adventure"), ui.rect("restart").position, ui.rect("restart").size, restart)
		if title_action.is_valid():
			_button(ui.text("return_title"), ui.rect("defeat_title").position, ui.rect("defeat_title").size, title_action)
	elif state.battle != null:
		var battle = state.battle
		var turn_label := Label.new()
		turn_label.text = ui.text("turn", [state.members[battle.turn].class_name])
		ui.place(turn_label, "turn")
		turn_label.add_theme_font_size_override("font_size", ui.font("turn"))
		add_child(turn_label)
		var skills: Array[Dictionary] = battle.available_skills()
		if skills.is_empty():
			_button(ui.text("attack"), ui.rect("attack").position, ui.rect("attack").size, combat.bind("attack"))
			_button(ui.text("defend"), ui.rect("defend").position, ui.rect("defend").size, combat.bind("defend"))
		else:
			_button(ui.text("attack"), ui.rect("attack_skill").position, ui.rect("attack_skill").size, combat.bind("attack"))
			_button(ui.text("defend"), ui.rect("defend_skill").position, ui.rect("defend_skill").size, combat.bind("defend"))
			if skills.size() == 1:
				var skill := skills[0]
				var button := _button(_skill_label(skill, battle), ui.rect("skill").position, ui.rect("skill").size, combat.bind("skill:" + skill.id))
				button.tooltip_text = SkillDetails.describe(skill, ui, {}, int(state.members[battle.turn].get("level", 1)))
				button.disabled = not battle.can_use(skill)
			else:
				var menu := MenuButton.new()
				menu.text = ui.text("skills")
				ui.place(menu, "skill")
				var popup := menu.get_popup()
				for i in skills.size():
					var skill := skills[i]
					popup.add_item(_skill_label(skill, battle), i)
					popup.set_item_tooltip(i, SkillDetails.describe(skill, ui, {}, int(state.members[battle.turn].get("level", 1))))
					popup.set_item_disabled(i, not battle.can_use(skill))
				popup.id_pressed.connect(func(i: int) -> void: combat.call("skill:" + skills[i].id))
				add_child(menu)
	elif not state.shop.is_empty():
		var formation: Dictionary = state.config.get("formation", {})
		var scroll := ScrollContainer.new()
		ui.place(scroll, "clinic_list")
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(scroll)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		var selector := OptionButton.new()
		selector.add_item(ui.text("shop_select"))
		selector.set_item_disabled(0, true)
		for index in state.members.size():
			var member: Dictionary = state.members[index]
			selector.add_item("%d. %s (%s)" % [index + 1, member.class_name, ui.text("member_level", [int(member.level)])])
		selector.select(state.shop_member + 1)
		selector.item_selected.connect(func(index: int) -> void: shop_action.call("select_member", str(index - 1)))
		list.add_child(selector)
		if state.shop_member < 0:
			for id: String in state.shop.stock:
				if not state.equipment.catalog.has(id):
					continue
				var item: Dictionary = state.equipment.catalog[id]
				ItemDetails.add_label(list, ui.text("equipment_candidate", [item.name]))
				ItemDetails.add_label(list, ItemDetails.describe(item, ui, formation))
		else:
			var member: Dictionary = state.members[state.shop_member]
			for id: String in state.shop.stock:
				if not state.equipment.catalog.has(id):
					continue
				var item: Dictionary = state.equipment.catalog[id]
				var slots: Array = ["accessory_1", "accessory_2"] if item.slot == "accessory" else [item.slot]
				for slot: String in slots:
					var preview: Dictionary = state.equipment.comparison(member, slot, id)
					var current: Dictionary = preview.current
					ItemDetails.add_label(list, "%s: %s" % [ItemDetails.term(ui, slot), ui.text("equipment_current", [current.get("name", ui.text("equipment_empty"))])])
					if not current.is_empty():
						ItemDetails.add_label(list, ItemDetails.describe(current, ui, formation))
					ItemDetails.add_label(list, ui.text("equipment_candidate", [item.name]))
					ItemDetails.add_label(list, ItemDetails.describe(item, ui, formation))
					for attribute: String in preview.delta:
						ItemDetails.add_label(list, ui.text("equipment_difference", [ItemDetails.attribute_label(ui, attribute), int(current.get("modifiers", {}).get(attribute, 0)), int(item.modifiers.get(attribute, 0)), "%+d" % int(preview.delta[attribute])]))
					var button := Button.new()
					button.text = ui.text("shop_buy", [int(item.price)]) if preview.compatible else ui.text("shop_incompatible")
					button.disabled = not preview.compatible or state.gold < int(item.price) or current.get("id", "") == id
					button.custom_minimum_size.y = 42
					button.pressed.connect(shop_action.bind("buy", id + ":" + slot))
					list.add_child(button)
		for id: String in state.equipment.inventory:
			if int(state.equipment.inventory[id]) <= 0:
				continue
			var item: Dictionary = state.equipment.catalog[id]
			ItemDetails.add_label(list, "%s x%d" % [item.name, int(state.equipment.inventory[id])])
			ItemDetails.add_label(list, ItemDetails.describe(item, ui, formation))
			var button := Button.new()
			button.text = ui.text("shop_sell", [item.name, int(item.sell_price)])
			button.custom_minimum_size.y = 42
			button.pressed.connect(shop_action.bind("sell", id))
			list.add_child(button)
		_button(ui.text("shop_leave"), ui.rect("clinic_leave").position, ui.rect("clinic_leave").size, shop_action.bind("leave", ""))
	else:
		var scroll := ScrollContainer.new()
		ui.place(scroll, "clinic_list")
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(scroll)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		for slot in state.members.size():
			var member := state.members[slot]
			var button := Button.new()
			button.text = ui.text("treat", [member.class_name, int(state.healer.cost), int(member.hp), int(member.max_hp)])
			button.custom_minimum_size.y = 42
			button.focus_mode = Control.FOCUS_NONE
			button.pressed.connect(heal.bind(slot))
			list.add_child(button)
		_button(ui.text("leave_clinic"), ui.rect("clinic_leave").position, ui.rect("clinic_leave").size, close_healer)

func _skill_label(skill: Dictionary, battle: RefCounted) -> String:
	if skill.combat.has("mp_cost"):
		return "%s (%d MP)" % [skill.name, int(skill.combat.mp_cost)]
	return ui.text("skill_uses", [skill.name, battle.remaining_uses(battle.turn, skill)])

func _button(title: String, at: Vector2, dimensions: Vector2, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.position = at
	button.size = dimensions
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	ui.style_button(button)
	add_child(button)
	return button
