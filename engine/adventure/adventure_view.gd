extends Control
## Touch-friendly presentation for the map, healer and turn-based encounter.

signal save_requested
signal title_requested

const Progression = preload("res://engine/party/progression.gd")
const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const MapRenderer = preload("res://engine/presentation/map_renderer.gd")
const AdventurePanel = preload("res://engine/presentation/adventure_panel.gd")
const BattleRenderer = preload("res://engine/presentation/battle_renderer.gd")
const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const PixelMotion = preload("res://engine/presentation/pixel_motion.gd")
const BattleAnimation = preload("res://engine/presentation/battle_animation.gd")
const AdventureState = preload("res://engine/adventure/adventure_state.gd")

var ui: UiSettings = UiSettings.new()
var state := AdventureState.new()
var atlas := PixelAtlas.new()
var motion := PixelMotion.new()
var battle_animation := BattleAnimation.new()
var presentation_battle: RefCounted
var walk_from := Vector2.ZERO
var walk_elapsed := 0.0
var facing := Vector2i.DOWN
var suspended := false
var held_direction := Vector2i.ZERO
var repeat_timer: Timer
var idle_timer: Timer
var npc_timer: Timer
var idle_clock := 0.0
var map_canvas: MapRenderer
var battle_renderer: BattleRenderer
var fade_overlay: ColorRect
var fade_tween: Tween
var last_scene_key := ""
var initial_party: Array[Dictionary]
var initial_config: Dictionary
var header: Label
var status: Label
var roster: Label
var controls: Control
var panel: Control
var equipment_member := -1
var character_page := "menu"
var title_dialog: ConfirmationDialog
var menu_open := false
var overlay_buttons: Dictionary = {}
const PartyMenu = preload("res://engine/presentation/party_menu.gd")
const EquipmentPanel = preload("res://engine/presentation/equipment_panel.gd")
const CharacterPanel = preload("res://engine/presentation/character_panel.gd")

func setup(config: Dictionary, party: Array[Dictionary], settings: UiSettings = null, shared_atlas: PixelAtlas = null, restored_state: RefCounted = null) -> void:
	if settings != null:
		ui = settings
	ui.apply_theme(self)
	initial_config = config.duplicate()
	initial_config.erase("visuals")
	initial_config = initial_config.duplicate(true)
	initial_party = party.duplicate(true)
	if restored_state == null:
		state.setup(config, party, -1, ui.catalog)
	else:
		state = restored_state
	if shared_atlas != null:
		atlas = shared_atlas
	else:
		atlas.setup(config.get("visuals", {}))
	motion.setup(config.get("visuals", {}))
	_reset_walk()
	set_process(false)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_canvas = MapRenderer.new()
	add_child(map_canvas)
	map_canvas.setup(state, atlas, motion, ui)
	battle_renderer = BattleRenderer.new()
	add_child(battle_renderer)
	battle_renderer.setup(state, atlas, motion, battle_animation, ui)
	repeat_timer = Timer.new()
	repeat_timer.one_shot = true
	repeat_timer.timeout.connect(_repeat_move)
	add_child(repeat_timer)
	idle_timer = Timer.new()
	idle_timer.wait_time = 0.125
	idle_timer.timeout.connect(_idle_tick)
	add_child(idle_timer)
	if motion.duration("idle") > 0.0 and not atlas.textures.is_empty():
		idle_timer.start()
	npc_timer = Timer.new()
	npc_timer.timeout.connect(_tick_npcs)
	add_child(npc_timer)
	header = _label("", ui.rect("header").position, ui.font("heading"), ui.rect("header").size)
	status = _label("", ui.rect("status").position, ui.font("body"), ui.rect("status").size)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	roster = _label("", ui.rect("roster").position, ui.font("body"), ui.rect("roster").size)
	controls = Control.new()
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(controls)
	_direction_button("↑", "up", Vector2i.UP)
	_direction_button("←", "left", Vector2i.LEFT)
	_direction_button("↓", "down", Vector2i.DOWN)
	_direction_button("→", "right", Vector2i.RIGHT)
	var menu_region := ui.rect("explore_menu" if ui.fullscreen_exploration else "equipment_menu")
	var menu_button := _button(controls, ui.text("explore_menu"), menu_region.position, menu_region.size, _open_menu)
	overlay_buttons["menu"] = menu_button
	var action_region := ui.rect("explore_action" if ui.fullscreen_exploration else "action")
	var action_button := _button(controls, ui.text("explore_action"), action_region.position, action_region.size, _interact)
	overlay_buttons["action"] = action_button
	if ui.fullscreen_exploration:
		ui.style_overlay_button(menu_button)
		ui.style_overlay_button(action_button)
	fade_overlay = ColorRect.new()
	fade_overlay.color = ui.color("fade")
	fade_overlay.color.a = 0
	fade_overlay.size = Vector2(640, 360)
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade_overlay)
	get_viewport().size_changed.connect(_resize_exploration)
	item_rect_changed.connect(_resize_exploration)
	_refresh()

func set_suspended(value: bool) -> void:
	suspended = value
	if value:
		_stop_repeat()
		# Release keyboard GUI focus and any open skill selection on backgrounding.
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and is_ancestor_of(focused):
			focused.release_focus()
		if panel != null:
			for child in panel.get_children():
				if child is MenuButton:
					child.get_popup().hide()

func _direction_button(title: String, key: String, direction: Vector2i) -> void:
	var region := ui.rect("explore_" + key if ui.fullscreen_exploration else key)
	var button := _button(controls, title, region.position, region.size, _move.bind(direction))
	overlay_buttons[key] = button
	if ui.fullscreen_exploration:
		ui.style_overlay_button(button)
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.add_theme_font_size_override("font_size", ui.font("direction"))
	button.button_down.connect(_start_repeat.bind(direction))
	button.button_up.connect(_release_repeat.bind(direction))

func _start_repeat(direction: Vector2i) -> void:
	if suspended or menu_open or not controls.visible:
		return
	held_direction = direction
	repeat_timer.start(0.28)

func _release_repeat(direction: Vector2i) -> void:
	if held_direction == direction:
		_stop_repeat()

func _stop_repeat() -> void:
	held_direction = Vector2i.ZERO
	if repeat_timer != null:
		repeat_timer.stop()

func _repeat_move() -> void:
	if suspended or not controls.visible or held_direction == Vector2i.ZERO:
		_stop_repeat()
		return
	_move(held_direction)
	if held_direction != Vector2i.ZERO and controls.visible:
		repeat_timer.start(maxf(0.16, motion.duration("walk")))

func _tick_npcs() -> void:
	if suspended or not controls.visible or presentation_battle != null:
		return
	var previous: Dictionary = {}
	for actor: Dictionary in state.active_npcs():
		previous[actor.definition.id] = Vector2(actor.position)
	if state.advance_npcs():
		map_canvas.animate_npcs(previous, minf(motion.duration("walk"), npc_timer.wait_time * 0.5))
		_redraw_map()

func _update_npc_timer() -> void:
	if not controls.visible or state.current_map().get("npcs", []).is_empty():
		npc_timer.stop()
		return
	var interval := float(state.current_map().get("npc_step_interval_ms", 1200)) / 1000.0
	if npc_timer.is_stopped() or not is_equal_approx(npc_timer.wait_time, interval):
		npc_timer.start(interval)

func _idle_tick() -> void:
	if suspended:
		return
	idle_clock = fposmod(idle_clock + 0.125, 60.0)
	if map_canvas.visible:
		_redraw_map()
	elif state.battle != null and presentation_battle == null:
		_redraw_battle()

func _scene_key() -> String:
	if state.game_over:
		return "defeat"
	if state.battle != null or presentation_battle != null:
		return "battle"
	if not state.shop.is_empty() and not state.shop_pending:
		return "shop_inventory"
	return state.map_id

func _update_transition() -> void:
	var key := _scene_key()
	if key != last_scene_key and not last_scene_key.is_empty() and motion.transition_duration > 0.0:
		if fade_tween != null and fade_tween.is_running():
			fade_tween.kill()
		fade_overlay.color.a = 0.85
		fade_tween = create_tween()
		fade_tween.tween_property(fade_overlay, "color:a", 0.0, motion.transition_duration)
	last_scene_key = key
	move_child(fade_overlay, -1)

func _camera_origin(position: Vector2) -> Vector2:
	return map_canvas.camera_origin(position)

func _redraw_map() -> void:
	if map_canvas != null:
		map_canvas.update_frame(_walk_position(), _walk_progress(), facing, idle_clock)

func _redraw_battle() -> void:
	battle_renderer.update_frame(presentation_battle, idle_clock)
	queue_redraw()

func _label(value: String, at: Vector2, font_size: int, dimensions: Vector2) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = at
	label.size = dimensions
	label.add_theme_font_size_override("font_size", font_size)
	add_child(label)
	return label

func _button(parent: Control, title: String, at: Vector2, dimensions: Vector2, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.position = at
	button.size = dimensions
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	ui.style_button(button)
	parent.add_child(button)
	return button

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	if not suspended and not event.echo and state.npc_dialogue_active and event.keycode in [KEY_ENTER, KEY_SPACE, KEY_ESCAPE]:
		_dismiss_dialogue()
		get_viewport().set_input_as_handled()
		return
	if suspended or state.npc_dialogue_active or menu_open or presentation_battle != null or state.game_over or state.battle != null or (not state.healer.is_empty() or not state.shop.is_empty()):
		return
	match event.keycode:
		KEY_UP, KEY_W: _move(Vector2i.UP)
		KEY_DOWN, KEY_S: _move(Vector2i.DOWN)
		KEY_LEFT, KEY_A: _move(Vector2i.LEFT)
		KEY_RIGHT, KEY_D: _move(Vector2i.RIGHT)
		KEY_ENTER, KEY_SPACE, KEY_E:
			if not event.echo:
				_interact()
		_: return
	get_viewport().set_input_as_handled()

func _interact() -> void:
	if suspended or presentation_battle != null or menu_open or equipment_member >= 0 or is_instance_valid(title_dialog) or not controls.visible:
		return
	_stop_repeat()
	if state.interact(facing):
		_reset_walk()
		_refresh()

func _move(direction: Vector2i) -> void:
	if suspended or state.npc_dialogue_active or presentation_battle != null or menu_open or equipment_member >= 0 or is_instance_valid(title_dialog):
		return
	facing = direction
	var old_map := state.map_id
	var old_cell := state.player
	if state.move(direction):
		if old_map != state.map_id:
			_stop_repeat()
		if old_map == state.map_id and old_cell != state.player and state.battle == null and state.healer.is_empty() and state.shop.is_empty():
			walk_from = Vector2(old_cell)
			walk_elapsed = 0.0
			set_process(motion.duration("walk") > 0.0)
		else:
			_reset_walk()
		# Ordinary steps only change the camera, location text and actor layer.
		# Transitions, battles and other modal changes still use a full refresh.
		if old_map == state.map_id and controls.visible and state.can_manage_equipment():
			_refresh_location()
			_redraw_map()
		else:
			_refresh()
	else:
		_redraw_map()

func _reset_walk() -> void:
	walk_from = Vector2(state.player)
	walk_elapsed = motion.duration("walk")

func _walk_progress() -> float:
	return clampf(walk_elapsed / maxf(motion.duration("walk"), 0.001), 0.0, 1.0) if motion.duration("walk") > 0.0 else 1.0

func _walk_position() -> Vector2:
	return walk_from.lerp(Vector2(state.player), _walk_progress())

func _process(delta: float) -> void:
	if suspended:
		return
	if presentation_battle != null:
		battle_animation.advance(delta)
		if not battle_animation.active():
			presentation_battle = null
			_refresh()
			set_process(false)
		else:
			header.text = _battle_header(presentation_battle, battle_animation.enemy_health)
			_redraw_battle()
	elif walk_elapsed < motion.duration("walk"):
		walk_elapsed = minf(walk_elapsed + delta, motion.duration("walk"))
		_redraw_map()
		if walk_elapsed >= motion.duration("walk"):
			set_process(false)
	else:
		set_process(false)

func _dismiss_dialogue() -> void:
	if not suspended and state.dismiss_npc_dialogue():
		_refresh()

func _heal(slot: int) -> void:
	if suspended:
		return
	state.heal(slot)
	_refresh()

func _close_healer() -> void:
	if suspended:
		return
	state.close_healer()
	_refresh()

func _battle_header(battle: RefCounted, health: Array[int]) -> String:
	var index: int = battle.selected_enemy
	var name: String = battle.enemy.name + (" #%d" % (index + 1) if health.size() > 1 else "")
	if battle.enemy.has("level"):
		name += " (" + ui.text("member_level", [battle.enemy.level]) + ")"
	return ui.text("battle_header", [name, health[index], int(battle.enemy.hp)])

func _combat(command: String) -> void:
	if suspended or presentation_battle != null or state.battle == null:
		return
	var battle = state.battle
	if command.begins_with("target:"):
		var target := command.trim_prefix("target:")
		if target.is_valid_int() and battle.select_enemy(int(target)):
			_refresh()
		return
	var hp: Array[int] = []
	for member in state.members:
		hp.append(int(member.hp))
	var enemy_health: Array[int] = battle.enemy_health.duplicate()
	if not state.combat_action(command):
		return
	battle_animation.start_group(hp, enemy_health, battle.last_events, motion)
	if battle_animation.active() and not atlas.textures.is_empty():
		presentation_battle = battle
		for child in panel.get_children():
			if child is BaseButton:
				child.disabled = true
			elif child is Label:
				child.text = ui.text("resolving")
		status.text = ui.text("resolving")
		set_process(true)
		_redraw_battle()
	else:
		_refresh()

func _restart() -> void:
	if suspended:
		return
	state.setup(initial_config, initial_party, -1, ui.catalog)
	map_canvas.invalidate()
	presentation_battle = null
	_reset_walk()
	_refresh()

func _refresh_location() -> void:
	header.text = state.current_map().name
	if state.config.has("zones") or state.current_map().has("terrain"):
		header.text = ui.text("zone_header", [header.text, state.zone_level()])
	status.text = state.message

func _refresh() -> void:
	_refresh_location()
	var lines: Array[String] = [ui.text("gold", [state.gold]), ""]
	for member: Dictionary in state.members:
		lines.append(ui.text("member_hp", [member.class_name, int(member.hp), int(member.max_hp)]))
		if member.has("mp"):
			lines.append("MP %d/%d" % [int(member.mp), int(member.max_mp)])
	roster.text = lines[0] if not atlas.textures.is_empty() else "\n".join(lines)
	if panel != null:
		remove_child(panel)
		panel.queue_free()
		panel = null
	var party_modal := menu_open or equipment_member >= 0
	var dialogue_open := state.npc_dialogue_active or not state.healer.is_empty() or state.shop_pending
	var modal := party_modal or dialogue_open or not state.shop.is_empty() or state.battle != null or state.game_over
	controls.visible = not modal
	map_canvas.visible = not modal or dialogue_open
	_update_npc_timer()
	roster.visible = not party_modal and not dialogue_open and (modal or not ui.fullscreen_exploration)
	status.visible = not party_modal and not dialogue_open
	_resize_exploration()
	if equipment_member >= 0:
		_stop_repeat()
		if character_page == "equipment_menu":
			header.text = ui.text("equipment_menu")
			panel = EquipmentPanel.new()
			add_child(panel)
			panel.setup(state, ui, equipment_member, _equipment_action)
		else:
			header.text = ui.text("party_menu_heading" if character_page == "menu" else character_page)
			panel = CharacterPanel.new()
			add_child(panel)
			panel.setup(state, ui, equipment_member, character_page, _equipment_action)
	elif menu_open:
		_stop_repeat()
		header.text = ui.text("party_menu_heading")
		panel = PartyMenu.new()
		add_child(panel)
		panel.setup(state, ui, atlas, _open_character, _close_menu,
			_request_save if not save_requested.get_connections().is_empty() else Callable(),
			_request_title if not title_requested.get_connections().is_empty() else Callable())
	elif modal:
		_stop_repeat()
		panel = AdventurePanel.new()
		add_child(panel)
		if state.battle != null:
			header.text = _battle_header(state.battle, state.battle.enemy_health)
		elif (not state.healer.is_empty() or not state.shop.is_empty()):
			header.text = state.shop.name if not state.shop.is_empty() else ui.text("clinic_header", [state.healer.name])
		panel.setup(state, ui, _combat, _heal, _close_healer, _restart, _shop_action, _request_title if not title_requested.get_connections().is_empty() else Callable(), atlas, _dismiss_dialogue)
	_update_transition()
	_redraw_battle()

func _draw() -> void:
	draw_rect(ui.rect("canvas"), ui.color("background"))
	if state.maps.is_empty() or menu_open or equipment_member >= 0 or (ui.fullscreen_exploration and map_canvas != null and map_canvas.visible):
		return
	draw_rect(ui.rect("sidebar"), ui.color("sidebar"))
	if not atlas.textures.is_empty():
		_draw_roster()
func _draw_sprite(texture: Texture2D, destination: Rect2) -> void:
	if texture != null:
		draw_texture_rect(texture, destination, false)

func _display_hp(index: int) -> int:
	return battle_animation.hp[index] if presentation_battle != null else int(state.members[index].hp)

func _xp_text(member: Dictionary) -> String:
	var rules: Dictionary = state.config.get("progression", {})
	if int(member.level) >= int(rules.max_level):
		return ui.text("max_level")
	return ui.text("member_xp", [member.xp, Progression.threshold(int(member.level) + 1, rules)])

func _draw_roster() -> void:
	var font: Font = ui.typeface()
	var row_height: float = minf(35.0, 156.0 / maxf(1.0, state.members.size()))
	for i in state.members.size():
		var member := state.members[i]
		var y := ui.rect("roster").position.y + 29.0 + i * row_height
		var icon_size := minf(30.0, row_height - 2.0)
		_draw_sprite(atlas.hero(member.class_id), Rect2(ui.rect("roster").position.x - 1.0, y, icon_size, icon_size))
		var left := ui.rect("roster").position.x + 3.0 + icon_size
		var bar_width := ui.rect("roster").end.x - 5.0 - left
		var hp := _display_hp(i)
		var ratio := float(hp) / maxf(1.0, float(member.max_hp))
		draw_string(font, Vector2(left, y + 10), ("%s %d/%d" % [member.class_name, hp, int(member.max_hp)]) + (" MP:%d" % int(member.mp) if member.has("mp") else ""), HORIZONTAL_ALIGNMENT_LEFT, bar_width, ui.font("small"), ui.color("text"))
		draw_rect(Rect2(left, y + 13, bar_width, 4), ui.color("hp_background"))
		draw_rect(Rect2(left, y + 13, bar_width * ratio, 4), ui.color("hp_healthy") if ratio > 0.3 else ui.color("hp_low"))
		if state.config.has("progression"):
			var rules: Dictionary = state.config.progression
			var level := int(member.level)
			var xp_ratio := 1.0
			if level < int(rules.max_level):
				var start := Progression.threshold(level, rules)
				var end := Progression.threshold(level + 1, rules)
				xp_ratio = clampf(float(int(member.xp) - start) / float(end - start), 0.0, 1.0)
			draw_string(font, Vector2(left, y + 27), ui.text("member_level", [level]) + " " + _xp_text(member), HORIZONTAL_ALIGNMENT_LEFT, bar_width, ui.font("small"), ui.color("text"))
			draw_rect(Rect2(left, y + 30, bar_width, 3), ui.color("hp_background"))
			draw_rect(Rect2(left, y + 30, bar_width * xp_ratio, 3), ui.color("accent"))


func _shop_action(action: String, id: String) -> void:
	if suspended:
		return
	match action:
		"accept": state.answer_shop(true)
		"decline": state.answer_shop(false)
		"select_member": state.select_shop_member(int(id))
		"buy":
			var parts := id.split(":", false, 1)
			if parts.size() == 2:
				state.buy_equipment(parts[0], parts[1])
		"sell": state.sell_equipment(id)
		"leave": state.close_shop()
	_refresh()

func _open_menu() -> void:
	if suspended or presentation_battle != null or not state.can_manage_equipment() or is_instance_valid(title_dialog):
		return
	_stop_repeat()
	_reset_walk()
	menu_open = true
	equipment_member = -1
	_refresh()

func _close_menu() -> void:
	if suspended or is_instance_valid(title_dialog):
		return
	menu_open = false
	equipment_member = -1
	_refresh()

func _open_character(index: int) -> void:
	_open_member(index, "menu")

func _open_equipment(index: int = 0) -> void:
	_open_member(index, "equipment_menu")

func _open_member(index: int, page: String) -> void:
	if suspended or presentation_battle != null or not state.can_manage_equipment() or is_instance_valid(title_dialog):
		return
	if index < 0 or index >= state.members.size():
		return
	menu_open = true
	equipment_member = index
	character_page = page
	_refresh()

func _equipment_action(action: String, slot: String, id: String) -> void:
	if suspended or equipment_member < 0:
		return
	match action:
		"close":
			if character_page == "menu":
				equipment_member = -1
			else:
				character_page = "menu"
		"page":
			if character_page == "menu" and id in ["character_sheet", "skills", "equipment_menu"]:
				character_page = id
		"select": equipment_member = clampi(int(id), 0, state.members.size() - 1)
		"formation": state.swap_formation(equipment_member, int(id))
		"equip": state.equip_inventory(equipment_member, slot, id)
		"unequip": state.unequip_inventory(equipment_member, slot)
	_refresh()

func can_save() -> bool:
	return not suspended and presentation_battle == null and equipment_member < 0 and not is_instance_valid(title_dialog) and state.can_manage_equipment()

func _request_save() -> void:
	if can_save():
		_stop_repeat()
		save_requested.emit()

func _request_title() -> void:
	if suspended or presentation_battle != null or (not state.game_over and not can_save()) or is_instance_valid(title_dialog):
		return
	_stop_repeat()
	var dialog := ConfirmationDialog.new()
	title_dialog = dialog
	dialog.dialog_text = ui.text("title_confirm")
	dialog.ok_button_text = ui.text("return_title")
	dialog.confirmed.connect(func():
		if not suspended:
			title_requested.emit()
		dialog.queue_free()
	)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()

## Expand only exploration; other screens keep their configured logical canvas.
func exploration_region() -> Rect2:
	return Rect2(-global_position, get_viewport_rect().size)

func _resize_exploration() -> void:
	if map_canvas == null or controls == null or fade_overlay == null:
		return
	var fullscreen := ui.fullscreen_exploration and map_canvas.visible
	var region := exploration_region() if fullscreen else ui.rect("canvas")
	if ui.fullscreen_exploration:
		var map_region := exploration_region()
		map_canvas.position = map_region.position
		map_canvas.size = map_region.size
		for key: String in overlay_buttons:
			var button: Button = overlay_buttons[key]
			var layout := ui.rect("explore_" + key)
			if key == "action":
				# Opposite the existing right-hand D-pad, anchored to the bottom-left.
				button.position = Vector2(map_region.position.x, map_region.end.y) + layout.position - Vector2(0, 360)
			else:
				var offset := layout.position - Vector2(640, 0)
				if key != "menu":
					offset.y -= 360
				button.position = Vector2(map_region.end.x, map_region.position.y if key == "menu" else map_region.end.y) + offset
			button.size = layout.size
	else:
		ui.place(map_canvas, "map")
	if fullscreen:
		ui.place(header, "explore_header")
		ui.place(status, "explore_status")
		header.position += region.position
		status.position += region.position
		for label: Label in [header, status]:
			label.add_theme_color_override("font_outline_color", ui.color("background"))
			label.add_theme_constant_override("outline_size", 4)
	else:
		ui.place(header, "header")
		ui.place(status, "status")
		for label: Label in [header, status]:
			label.remove_theme_color_override("font_outline_color")
			label.remove_theme_constant_override("outline_size")
	fade_overlay.position = region.position
	fade_overlay.size = region.size
	_redraw_map()
	queue_redraw()
