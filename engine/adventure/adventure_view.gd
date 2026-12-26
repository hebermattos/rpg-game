extends Control
## Touch-friendly presentation for the map, healer and turn-based encounter.

signal save_requested
signal title_requested
signal exit_requested

const ExplorationControls = preload("res://engine/presentation/exploration_controls.gd")
const AdventureRoster = preload("res://engine/presentation/adventure_roster.gd")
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
const Chiptune = preload("res://engine/presentation/chiptune.gd")
var exploration_player: AudioStreamPlayer
var battle_player: AudioStreamPlayer

var suspended := false
var held_direction: Vector2i:
	get: return controls.held_direction if controls != null else Vector2i.ZERO
var repeat_timer: Timer:
	get: return controls.repeat_timer if controls != null else null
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
var controls: ExplorationControls
var panel: Control
var equipment_member := -1
var character_page := "menu"
var leave_dialog: ConfirmationDialog
var menu_open := false
var overlay_buttons: Dictionary:
	get: return controls.buttons if controls != null else {}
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
	atlas.clear_area()
	atlas.activate_map(state.current_map())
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
	controls = ExplorationControls.new()
	add_child(controls)
	controls.setup(ui, motion.duration("walk"))
	controls.movement_requested.connect(_move)
	controls.menu_requested.connect(_open_menu)
	controls.action_requested.connect(_interact)
	state.events.map_entered.connect(_on_map_entered)
	state.events.interaction_changed.connect(_on_interaction_changed)
	state.events.battle_started.connect(_on_battle_started)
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
	if controls != null:
		controls.suspended = value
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

# Compatibility commands used by desktop controls and integration tests.
func _start_repeat(direction: Vector2i) -> void:
	if not suspended and not menu_open and controls.visible:
		controls.start_repeat(direction)

func _release_repeat(direction: Vector2i) -> void:
	controls.release_repeat(direction)

func _stop_repeat() -> void:
	if controls != null:
		controls.stop_repeat()

func _repeat_move() -> void:
	controls.repeat_move()

# Domain events stop held input; presentation refresh remains command-driven
# so combat playback can finish before the next screen is presented.
func _on_map_entered(_previous: String, _current: String) -> void:
	_stop_repeat()
	atlas.activate_map(state.current_map())

func _on_interaction_changed(_kind: String, opened: bool) -> void:
	if opened:
		_stop_repeat()

func _on_battle_started(_ids: Array) -> void:
	_stop_repeat()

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

## A message without choices accepts a fresh pointer press anywhere on the map.
## Defer closing until input dispatch ends so emulated touch/mouse pairs cannot
## also activate the newly visible movement controls.
func _input(event: InputEvent) -> void:
	if suspended or not state.npc_dialogue_active or not is_instance_valid(panel):
		return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		get_viewport().set_input_as_handled()
		if event.pressed:
			call_deferred("_dismiss_pointer_dialogue", panel.get_instance_id())

func _dismiss_pointer_dialogue(panel_id: int) -> void:
	if is_instance_valid(panel) and panel.get_instance_id() == panel_id:
		_dismiss_dialogue()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	if not suspended and not event.echo and state.npc_dialogue_active:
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
	if suspended or presentation_battle != null or menu_open or equipment_member >= 0 or is_instance_valid(leave_dialog) or not controls.visible:
		return
	_stop_repeat()
	if state.interact(facing):
		_reset_walk()
		_refresh()

func _move(direction: Vector2i) -> void:
	if suspended or state.npc_dialogue_active or presentation_battle != null or menu_open or equipment_member >= 0 or is_instance_valid(leave_dialog):
		return
	facing = direction
	var old_map := state.map_id
	var old_cell := state.player
	var old_message := state.message
	if state.move(direction):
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
		if state.message != old_message:
			status.text = state.message
		_redraw_map()

func _reset_walk() -> void:
	walk_from = Vector2(state.player)
	walk_elapsed = motion.duration("walk")

func _walk_progress() -> float:
	return clampf(walk_elapsed / maxf(motion.duration("walk"), 0.001), 0.0, 1.0) if motion.duration("walk") > 0.0 else 1.0

func _walk_position() -> Vector2:
	return walk_from.lerp(Vector2(state.player), _walk_progress())

func _process(delta: float) -> void:
	_sync_music()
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

## Keep music mutually exclusive and preserve exploration playback position.
func _sync_music() -> void:
	var fighting := not state.game_over and (state.battle != null or presentation_battle != null)
	if is_instance_valid(exploration_player):
		exploration_player.stream_paused = suspended or fighting or state.game_over
	if not is_instance_valid(battle_player) or battle_player.stream == null:
		return
	if fighting:
		if not battle_player.playing and not suspended:
			battle_player.play()
		battle_player.stream_paused = suspended
	elif battle_player.playing:
		battle_player.stop()

func _refresh_location() -> void:
	header.text = state.current_map().name
	if state.config.has("zones") or state.current_map().has("terrain") or state.current_map().has("zone_level"):
		header.text = ui.text("zone_header", [header.text, state.zone_level()])
	status.text = state.message

func _refresh() -> void:
	if battle_player == null and not ui.battle_music.is_empty():
		battle_player = AudioStreamPlayer.new()
		battle_player.stream = Chiptune.render(ui.battle_music)
		battle_player.volume_db = float(ui.battle_music.get("volume_db", -14))
		add_child(battle_player)
	if exploration_player == null and not ui.exploration_music.is_empty():
		exploration_player = AudioStreamPlayer.new()
		exploration_player.stream = Chiptune.render(ui.exploration_music)
		exploration_player.volume_db = float(ui.exploration_music.get("volume_db", -19))
		add_child(exploration_player)
		if exploration_player.stream != null:
			exploration_player.play()
	_sync_music()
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
			_request_title if not title_requested.get_connections().is_empty() else Callable(),
			_request_exit if not exit_requested.get_connections().is_empty() else Callable())
	elif modal:
		_stop_repeat()
		panel = AdventurePanel.new()
		add_child(panel)
		if state.battle != null:
			header.text = _battle_header(state.battle, state.battle.enemy_health)
		elif (not state.healer.is_empty() or not state.shop.is_empty()):
			header.text = state.shop.name if not state.shop.is_empty() else ui.text("clinic_header", [state.healer.name])
		panel.setup(state, ui, _combat, _heal, _close_healer, _restart, _shop_action, _request_title if not title_requested.get_connections().is_empty() else Callable(), atlas)
	_update_transition()
	_redraw_battle()

func _draw() -> void:
	draw_rect(ui.rect("canvas"), ui.color("background"))
	if not state.has_active_map() or menu_open or equipment_member >= 0 or (ui.fullscreen_exploration and map_canvas != null and map_canvas.visible):
		return
	draw_rect(ui.rect("sidebar"), ui.color("sidebar"))
	if not atlas.textures.is_empty():
		_draw_roster()
func _display_hp(index: int) -> int:
	return battle_animation.hp[index] if presentation_battle != null else int(state.members[index].hp)

func _draw_roster() -> void:
	AdventureRoster.draw(self, state, ui, atlas, battle_animation.hp if presentation_battle != null else [])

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
		"buy_consumable": state.buy_consumable(id)
		"sell": state.sell_equipment(id)
		"leave": state.close_shop()
	_refresh()

func _open_menu() -> void:
	if suspended or presentation_battle != null or not state.can_manage_equipment() or is_instance_valid(leave_dialog):
		return
	_stop_repeat()
	_reset_walk()
	menu_open = true
	equipment_member = -1
	_refresh()

func _close_menu() -> void:
	if suspended or is_instance_valid(leave_dialog):
		return
	menu_open = false
	equipment_member = -1
	_refresh()

func _open_character(index: int) -> void:
	_open_member(index, "menu")

func _open_equipment(index: int = 0) -> void:
	_open_member(index, "equipment_menu")

func _open_member(index: int, page: String) -> void:
	if suspended or presentation_battle != null or not state.can_manage_equipment() or is_instance_valid(leave_dialog):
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
			if character_page == "menu" and id in ["character_sheet", "skills", "equipment_menu", "items"]:
				character_page = id
		"select": equipment_member = clampi(int(id), 0, state.members.size() - 1)
		"formation": state.swap_formation(equipment_member, int(id))
		"equip": state.equip_inventory(equipment_member, slot, id)
		"unequip": state.unequip_inventory(equipment_member, slot)
		"use_item": state.use_consumable(id, equipment_member)
	_refresh()

func can_save() -> bool:
	return not suspended and presentation_battle == null and equipment_member < 0 and not is_instance_valid(leave_dialog) and state.can_manage_equipment()

func _request_save() -> void:
	if can_save():
		_stop_repeat()
		save_requested.emit()

func _request_title() -> void:
	if suspended or presentation_battle != null or (not state.game_over and not can_save()) or is_instance_valid(leave_dialog):
		return
	_confirm_leave("title_confirm", "return_title", func(): title_requested.emit())

func _request_exit() -> void:
	if not menu_open or not can_save() or exit_requested.get_connections().is_empty():
		return
	_confirm_leave("exit_confirm", "exit_game", func(): exit_requested.emit())

func _confirm_leave(message_key: String, action_key: String, action: Callable) -> void:
	_stop_repeat()
	var dialog := ConfirmationDialog.new()
	leave_dialog = dialog
	dialog.title = ui.text(action_key)
	dialog.dialog_text = ui.text(message_key)
	dialog.ok_button_text = ui.text(action_key)
	dialog.cancel_button_text = ui.text("cancel")
	dialog.confirmed.connect(func():
		if not suspended:
			action.call()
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
		controls.resize_overlay(map_region)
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
