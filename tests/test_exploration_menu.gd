extends SceneTree

const AudioTeardown = preload("res://tests/support/audio_teardown.gd")

const Main = preload("res://games/demo/main.tscn")
const PartyMenu = preload("res://engine/presentation/party_menu.gd")
const EquipmentPanel = preload("res://engine/presentation/equipment_panel.gd")
const CharacterPanel = preload("res://engine/presentation/character_panel.gd")
const SkillDetails = preload("res://engine/presentation/skill_details.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)

func _run() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	main.title_view.start_button.pressed.emit()
	if main.language_view != null:
		main.language_view.buttons["en"].pressed.emit()
	main._party_confirmed(main.party_view.roster.snapshot())
	var view = main.active_view
	root.size = Vector2i(640, 360)
	await process_frame
	await process_frame
	check(view.map_canvas.get_global_rect() == view.get_viewport_rect(), "Map occupies the complete display")
	check(not view.roster.visible and view.controls.visible, "Party sidebar is hidden during fullscreen exploration")
	var menu: Button = view.overlay_buttons.menu
	var down: Button = view.overlay_buttons.down
	var action: Button = view.overlay_buttons.action
	for key: String in view.overlay_buttons:
		var button: Button = view.overlay_buttons[key]
		var style := button.get_theme_stylebox("normal") as StyleBoxFlat
		check(style.bg_color.a < 1.0 and style.bg_color.a >= 0.0 and view.get_viewport_rect().encloses(button.get_global_rect()), "Transparent, accessible touch control: " + key)
	var initial_menu := menu.get_global_rect()
	var initial_down := down.get_global_rect()
	var initial_action := action.get_global_rect()
	root.size = Vector2i(960, 360)
	await process_frame
	await process_frame
	check(view.map_canvas.get_global_rect() == view.get_viewport_rect(), "Map expands to wide display")
	check(view.map_canvas.terrain.size.x >= view.map_canvas.size.x and view.map_canvas.terrain.size.y >= view.map_canvas.size.y, "Starter village terrain covers the wide display")
	check(view.map_canvas.tile_size <= view.map_canvas.base_tile_size * 2.0, "Fullscreen zoom remains bounded")
	check(is_equal_approx(menu.get_global_rect().end.x, initial_menu.end.x + 320) and is_equal_approx(down.get_global_rect().end.x, initial_down.end.x + 320), "Controls follow right edge when viewport widens")
	check(is_equal_approx(action.get_global_rect().position.x, initial_action.position.x), "Action stays anchored to the left on wide displays")
	var old_position: Vector2i = view.state.player
	var encounter_rng: int = view.state.random_encounters.rng.state
	action.pressed.emit()
	check(view.state.player == old_position and view.panel == null and view.state.random_encounters.rng.state == encounter_rng, "Action without a target does not move or roll an encounter")
	# Exercise the new button through the actual viewport input path.
	var villagers: Array = view.state.active_npcs()
	villagers[0].position = Vector2i(5, 4)
	villagers[1].position = Vector2i(9, 4)
	view.state.player = Vector2i(5, 5)
	view._move(Vector2i.UP)
	var action_click := InputEventMouseButton.new()
	action_click.button_index = MOUSE_BUTTON_LEFT
	action_click.position = action.get_global_rect().get_center()
	action_click.pressed = true
	root.push_input(action_click)
	action_click = action_click.duplicate()
	action_click.pressed = false
	root.push_input(action_click)
	check(view.state.npc_dialogue_active and not view.controls.visible and view.state.player == Vector2i(5, 5), "Touch action opens dialogue with the faced NPC without moving")
	# Tap over the hidden directional button: dismissal must not also move.
	var dismiss_touch := InputEventScreenTouch.new()
	dismiss_touch.position = down.get_global_rect().get_center()
	dismiss_touch.pressed = true
	root.push_input(dismiss_touch)
	dismiss_touch = dismiss_touch.duplicate()
	dismiss_touch.pressed = false
	root.push_input(dismiss_touch)
	await process_frame
	check(not view.state.npc_dialogue_active and view.controls.visible and view.state.player == Vector2i(5, 5), "Touch anywhere dismisses a message without moving")
	# Keyboard uses the same interaction path.
	var key := InputEventKey.new()
	key.keycode = KEY_E
	key.pressed = true
	view._unhandled_key_input(key)
	check(view.state.npc_dialogue_active, "Keyboard action opens dialogue")
	var dismiss_key := InputEventKey.new()
	dismiss_key.keycode = KEY_DOWN
	dismiss_key.pressed = true
	root.push_input(dismiss_key)
	check(not view.state.npc_dialogue_active and view.state.player == Vector2i(5, 5), "Directional key dismisses without moving")
	view.state.player = old_position
	view.state.roaming_npcs.map_id = ""
	view.facing = Vector2i.DOWN
	view._reset_walk()
	view._refresh()
	view._start_repeat(Vector2i.RIGHT)
	menu.pressed.emit()
	check(view.panel is PartyMenu and view.menu_open and not view.controls.visible and not view.map_canvas.visible, "Menu opens party overview and hides exploration controls")
	check(view.held_direction == Vector2i.ZERO and view.repeat_timer.is_stopped(), "Menu opening cancels held input")
	if not view.panel is PartyMenu:
		quit(1)
		return
	check(view.panel.member_buttons.size() == view.state.members.size(), "Every party member has a detail action")
	await process_frame
	for button: Button in view.panel.member_buttons:
		check(view.get_viewport_rect().encloses(button.get_global_rect()), "Character action is within display")
	check(_find_button(view.panel, "Save") != null and _find_button(view.panel, "Title") != null and _find_button(view.panel, "Exit game") != null and _find_button(view.controls, "Save") == null, "Save, title and exit are available in the party menu")
	view._move(Vector2i.RIGHT)
	check(view.state.player == old_position, "Party menu blocks movement")
	# Click the card body (not merely emit its button signal).
	var card_position: Vector2 = view.panel.member_buttons[2].get_global_rect().get_center()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = card_position
	click.pressed = true
	root.push_input(click)
	click = click.duplicate()
	click.pressed = false
	root.push_input(click)
	check(view.panel is CharacterPanel and view.equipment_member == 2 and view.character_page == "menu", "Selected character opens matching submenu")
	for title: String in ["Character sheet", "Skills", "Equipment"]:
		check(_find_button(view.panel, title) != null, "Character submenu includes " + title)
	_find_button(view.panel, "Character sheet").pressed.emit()
	check(view.panel is CharacterPanel and view.character_page == "character_sheet" and view.equipment_member == 2, "Sheet retains selected hero")
	check(_has_label(view.panel, view.ui.text("party_menu_hp", [int(view.state.members[2].hp), int(view.state.members[2].max_hp)])), "Sheet displays hero resources")
	_find_button(view.panel, "Back").pressed.emit()
	check(view.character_page == "menu" and view.equipment_member == 2, "Sheet back preserves selected hero")
	_find_button(view.panel, "Skills").pressed.emit()
	check(view.panel is CharacterPanel and view.character_page == "skills", "Skills page opens")
	for skill: Dictionary in view.state.members[2].skills:
		check(_has_label(view.panel, skill.name), "Skills page lists " + str(skill.name))
		check(_has_label(view.panel, SkillDetails.describe(skill, view.ui, {}, int(view.state.members[2].level))), "Skills show costs, effects and unlock status")
	_find_button(view.panel, "Back").pressed.emit()
	_find_button(view.panel, "Equipment").pressed.emit()
	check(view.panel is EquipmentPanel and view.equipment_member == 2, "Equipment opens for selected hero")
	_find_button(view.panel, "Back").pressed.emit()
	check(view.panel is CharacterPanel and view.character_page == "menu" and view.equipment_member == 2, "Equipment back returns to selected character")
	_find_button(view.panel, "Back").pressed.emit()
	check(view.panel is PartyMenu and view.menu_open and view.equipment_member == -1, "Back returns to party overview")
	_find_button(view.panel, "Resume").pressed.emit()
	check(view.controls.visible and view.map_canvas.visible and not view.menu_open, "Resume returns to fullscreen exploration")
	down.pressed.emit()
	check(view.state.player != old_position, "Touch movement works after closing menu")
	view.state._start_battle("mire_slime")
	view._refresh()
	check(not view.controls.visible and not view.map_canvas.visible and view.roster.visible, "Combat retains contextual interface")
	menu.pressed.emit()
	action.pressed.emit()
	check(not view.menu_open and view.state.battle != null, "Exploration controls cannot act during battle")
	main.queue_free()
	await AudioTeardown.drain(self)
	print("%d fullscreen exploration and menu checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _find_button(node: Node, title: String) -> Button:
	if node is Button and node.text == title:
		return node
	for child in node.get_children():
		var result := _find_button(child, title)
		if result != null:
			return result
	return null

func _has_label(node: Node, value: String) -> bool:
	if node is Label and node.text == value:
		return true
	for child in node.get_children():
		if _has_label(child, value):
			return true
	return false
