extends Control
## Builds the existing battle, clinic and defeat actions independently of exploration.

const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const AdventureState = preload("res://engine/adventure/adventure_state.gd")
var ui: UiSettings

func setup(state: AdventureState, settings: UiSettings, combat: Callable, heal: Callable, close_healer: Callable, restart: Callable, shop_action: Callable = Callable()) -> void:
	ui = settings
	if state.game_over:
		_button(ui.text("restart_adventure"), ui.rect("restart").position, ui.rect("restart").size, restart)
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
				button.disabled = not battle.can_use(skill)
			else:
				var menu := MenuButton.new()
				menu.text = ui.text("skills")
				ui.place(menu, "skill")
				var popup := menu.get_popup()
				for i in skills.size():
					var skill := skills[i]
					popup.add_item(_skill_label(skill, battle), i)
					popup.set_item_disabled(i, not battle.can_use(skill))
				popup.id_pressed.connect(func(i: int) -> void: combat.call("skill:" + skills[i].id))
				add_child(menu)
	elif not state.shop.is_empty():
		var scroll := ScrollContainer.new()
		ui.place(scroll, "clinic_list")
		add_child(scroll)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		for id: String in state.shop.stock:
			if not state.equipment.catalog.has(id):
				continue
			var item: Dictionary = state.equipment.catalog[id]
			var button := Button.new()
			button.text = "Buy %s - %d G" % [item.name, int(item.price)]
			button.disabled = state.gold < int(item.price)
			button.custom_minimum_size.y = 42
			button.pressed.connect(shop_action.bind("buy", id))
			list.add_child(button)
		for id: String in state.equipment.inventory:
			if int(state.equipment.inventory[id]) <= 0:
				continue
			var item: Dictionary = state.equipment.catalog[id]
			var button := Button.new()
			button.text = "Sell %s - %d G" % [item.name, int(item.sell_price)]
			button.custom_minimum_size.y = 42
			button.pressed.connect(shop_action.bind("sell", id))
			list.add_child(button)
		_button("Leave shop", ui.rect("clinic_leave").position, ui.rect("clinic_leave").size, shop_action.bind("leave", ""))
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
