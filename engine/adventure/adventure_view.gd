extends Control
## Touch-friendly presentation for the map, healer and turn-based encounter.

const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const PixelMotion = preload("res://engine/presentation/pixel_motion.gd")
const BattleAnimation = preload("res://engine/presentation/battle_animation.gd")
const AdventureState = preload("res://engine/adventure/adventure_state.gd")
const BG := Color("#142124")
const FLOOR := Color("#526f48")
const WALL := Color("#374c3b")
const GOLD := Color("#ffc963")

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
var idle_clock := 0.0
var map_canvas: Control
var map_layer: Control
var fade_overlay: ColorRect
var fade_tween: Tween
var last_scene_key := ""
const MAP_SIZE := Vector2(420, 258)
const TILE_SIZE := 40.0
var initial_party: Array[Dictionary]
var initial_config: Dictionary
var header: Label
var status: Label
var roster: Label
var controls: Control
var panel: Control

func setup(config: Dictionary, party: Array[Dictionary]) -> void:
	initial_config = config.duplicate(true)
	initial_party = party.duplicate(true)
	state.setup(config, party)
	atlas.setup(config.get("visuals", {}))
	motion.setup(config.get("visuals", {}))
	_reset_walk()
	set_process(false)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_canvas = Control.new()
	map_canvas.position = Vector2(16, 38)
	map_canvas.size = MAP_SIZE
	map_canvas.clip_contents = true
	map_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(map_canvas)
	map_layer = Control.new()
	map_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_canvas.add_child(map_layer)
	map_layer.draw.connect(_draw_map)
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
	header = _label("", Vector2(16, 6), 20, Vector2(450, 26))
	status = _label("", Vector2(16, 306), 13, Vector2(418, 50))
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	roster = _label("", Vector2(452, 8), 13, Vector2(180, 190))
	controls = Control.new()
	add_child(controls)
	_direction_button("↑", Vector2(512, 202), Vector2i.UP)
	_direction_button("←", Vector2(453, 261), Vector2i.LEFT)
	_direction_button("↓", Vector2(512, 261), Vector2i.DOWN)
	_direction_button("→", Vector2(571, 261), Vector2i.RIGHT)
	fade_overlay = ColorRect.new()
	fade_overlay.color = Color(0.02, 0.04, 0.05, 0)
	fade_overlay.size = Vector2(640, 360)
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade_overlay)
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

func _direction_button(title: String, at: Vector2, direction: Vector2i) -> void:
	var button := _button(controls, title, at, Vector2(56, 56), _move.bind(direction))
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.add_theme_font_size_override("font_size", 26)
	button.button_down.connect(_start_repeat.bind(direction))
	button.button_up.connect(_release_repeat.bind(direction))

func _start_repeat(direction: Vector2i) -> void:
	if suspended or not controls.visible:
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

func _idle_tick() -> void:
	if suspended:
		return
	idle_clock = fposmod(idle_clock + 0.125, 60.0)
	if map_canvas.visible:
		map_layer.queue_redraw()
	elif state.battle != null and presentation_battle == null:
		queue_redraw()

func _scene_key() -> String:
	if state.game_over:
		return "defeat"
	if state.battle != null or presentation_battle != null:
		return "battle"
	if not state.healer.is_empty():
		return "clinic_dialog"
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
	var rows: Array = state.current_map().rows
	var dimensions := Vector2(rows[0].length(), rows.size()) * TILE_SIZE
	var desired := MAP_SIZE * 0.5 - (position + Vector2(0.5, 0.5)) * TILE_SIZE
	for axis in 2:
		if dimensions[axis] <= MAP_SIZE[axis]:
			desired[axis] = (MAP_SIZE[axis] - dimensions[axis]) * 0.5
		else:
			desired[axis] = clampf(desired[axis], MAP_SIZE[axis] - dimensions[axis], 0.0)
	return desired.round()

func _redraw_map() -> void:
	if map_canvas == null or not map_canvas.visible:
		return
	var rows: Array = state.current_map().rows
	map_layer.size = Vector2(rows[0].length(), rows.size()) * TILE_SIZE
	map_layer.position = _camera_origin(_walk_position())
	map_layer.queue_redraw()

func _label(value: String, at: Vector2, font_size: int, dimensions: Vector2) -> Label:
	var label := Label.new()
	label.text = value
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
	for key: String in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#344e50") if key == "normal" else (Color("#456560") if key == "hover" else Color("#20383b"))
		style.border_color = Color("#8aab92")
		style.set_border_width_all(1)
		style.set_corner_radius_all(5)
		button.add_theme_stylebox_override(key, style)
	parent.add_child(button)
	return button

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	if suspended or presentation_battle != null or state.game_over or state.battle != null or not state.healer.is_empty():
		return
	match event.keycode:
		KEY_UP, KEY_W: _move(Vector2i.UP)
		KEY_DOWN, KEY_S: _move(Vector2i.DOWN)
		KEY_LEFT, KEY_A: _move(Vector2i.LEFT)
		KEY_RIGHT, KEY_D: _move(Vector2i.RIGHT)
		_: return
	get_viewport().set_input_as_handled()

func _move(direction: Vector2i) -> void:
	if suspended or presentation_battle != null:
		return
	facing = direction
	var old_map := state.map_id
	var old_cell := state.player
	if state.move(direction):
		if old_map == state.map_id and old_cell != state.player and state.battle == null and state.healer.is_empty():
			walk_from = Vector2(old_cell)
			walk_elapsed = 0.0
			set_process(motion.duration("walk") > 0.0)
		else:
			_reset_walk()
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
			header.text = "Battle  |  %s  %d/%d HP" % [presentation_battle.enemy.name, battle_animation.enemy_hp, int(presentation_battle.enemy.hp)]
			queue_redraw()
	elif walk_elapsed < motion.duration("walk"):
		walk_elapsed = minf(walk_elapsed + delta, motion.duration("walk"))
		_redraw_map()
		if walk_elapsed >= motion.duration("walk"):
			set_process(false)
	else:
		set_process(false)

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

func _combat(command: String) -> void:
	if suspended or presentation_battle != null or state.battle == null:
		return
	var battle = state.battle
	var hp: Array[int] = []
	for member in state.members:
		hp.append(int(member.hp))
	var enemy_hp: int = battle.enemy_hp
	if not state.combat_action(command):
		return
	battle_animation.start(hp, enemy_hp, battle.last_events, motion)
	if battle_animation.active() and not atlas.textures.is_empty():
		presentation_battle = battle
		for child in panel.get_children():
			if child is Button:
				child.disabled = true
			elif child is Label:
				child.text = "Resolving turn..."
		status.text = "Resolving turn..."
		set_process(true)
		queue_redraw()
	else:
		_refresh()

func _restart() -> void:
	if suspended:
		return
	state.setup(initial_config, initial_party)
	presentation_battle = null
	_reset_walk()
	_refresh()

func _refresh() -> void:
	header.text = state.current_map().name
	status.text = state.message
	var lines: Array[String] = ["Gold: %d" % state.gold, ""]
	for member: Dictionary in state.members:
		lines.append("%s  %d/%d HP" % [member.class_name, int(member.hp), int(member.max_hp)])
	roster.text = lines[0] if not atlas.textures.is_empty() else "\n".join(lines)
	if panel != null:
		remove_child(panel)
		panel.queue_free()
		panel = null
	var modal := not state.healer.is_empty() or state.battle != null or state.game_over
	controls.visible = not modal
	map_canvas.visible = not modal
	if modal:
		_stop_repeat()
		panel = Control.new()
		add_child(panel)
		if state.game_over:
			_button(panel, "Restart adventure", Vector2(100, 185), Vector2(235, 50), _restart)
		elif state.battle != null:
			var battle = state.battle
			header.text = "Battle  |  %s  %d/%d HP" % [battle.enemy.name, battle.enemy_hp, int(battle.enemy.hp)]
			var turn_label := Label.new()
			turn_label.text = "Turn: %s" % state.members[battle.turn].class_name
			turn_label.position = Vector2(28, 194)
			turn_label.add_theme_font_size_override("font_size", 18)
			panel.add_child(turn_label)
			var skills: Array[Dictionary] = battle.available_skills()
			if skills.is_empty():
				_button(panel, "Attack", Vector2(26, 236), Vector2(192, 48), _combat.bind("attack"))
				_button(panel, "Defend", Vector2(231, 236), Vector2(192, 48), _combat.bind("defend"))
			else:
				_button(panel, "Attack", Vector2(26, 236), Vector2(91, 48), _combat.bind("attack"))
				_button(panel, "Defend", Vector2(332, 236), Vector2(91, 48), _combat.bind("defend"))
				if skills.size() == 1:
					var skill := skills[0]
					var button := _button(panel, "%s (%d)" % [skill.name, battle.remaining_uses(battle.turn, skill)], Vector2(123, 236), Vector2(203, 48), _combat.bind("skill:" + skill.id))
					button.disabled = not battle.can_use(skill)
				else:
					var menu := MenuButton.new()
					menu.text = "Skills"
					menu.position = Vector2(123, 236)
					menu.size = Vector2(203, 48)
					var popup := menu.get_popup()
					for i in skills.size():
						var skill := skills[i]
						popup.add_item("%s (%d)" % [skill.name, battle.remaining_uses(battle.turn, skill)], i)
						popup.set_item_disabled(i, not battle.can_use(skill))
					popup.id_pressed.connect(func(i: int) -> void: _combat("skill:" + skills[i].id))
					panel.add_child(menu)
		else:
			header.text = "%s  |  Clinic" % state.healer.name
			var scroll := ScrollContainer.new()
			scroll.position = Vector2(20, 48)
			scroll.size = Vector2(404, 200)
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			panel.add_child(scroll)
			var list := VBoxContainer.new()
			list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			scroll.add_child(list)
			for slot in state.members.size():
				var member := state.members[slot]
				var button := Button.new()
				button.text = "Treat %s (%d gold)  %d/%d HP" % [member.class_name, int(state.healer.cost), int(member.hp), int(member.max_hp)]
				button.custom_minimum_size.y = 42
				button.focus_mode = Control.FOCUS_NONE
				button.pressed.connect(_heal.bind(slot))
				list.add_child(button)
			_button(panel, "Leave clinic", Vector2(20, 254), Vector2(404, 42), _close_healer)
	_update_transition()
	_redraw_map()
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(640, 360)), BG)
	if state.maps.is_empty():
		return
	draw_rect(Rect2(Vector2(442, 0), Vector2(198, 360)), Color("#203238"))
	if not atlas.textures.is_empty():
		_draw_roster()
	if (presentation_battle != null or state.battle != null) and not atlas.textures.is_empty():
		_draw_battle_art()
		return
	if state.battle != null:
		draw_set_transform(Vector2(218, 124))
		match state.battle.enemy.get("appearance", "slime"):
			"wolf":
				var fur := Color("#9b8c78")
				draw_colored_polygon(PackedVector2Array([Vector2(-60, 26), Vector2(-47, -28), Vector2(-4, -35), Vector2(17, -58), Vector2(29, -31), Vector2(50, -47), Vector2(50, -8), Vector2(67, 7), Vector2(34, 34)]), fur)
				draw_circle(Vector2(34, -15), 5, GOLD)
				draw_rect(Rect2(Vector2(-42, 19), Vector2(15, 26)), fur)
				draw_rect(Rect2(Vector2(18, 23), Vector2(15, 22)), fur)
			"beetle":
				var shell := Color("#8a9ba7")
				for i in 3:
					var y := -20 + i * 21
					draw_line(Vector2(-20, y), Vector2(-63, y + 12), shell, 7)
					draw_line(Vector2(20, y), Vector2(63, y + 12), shell, 7)
				draw_circle(Vector2.ZERO, 43, shell)
				draw_circle(Vector2(0, -35), 22, Color("#54646f"))
				draw_line(Vector2.ZERO + Vector2(0, -20), Vector2(0, 38), BG, 3)
			_:
				draw_circle(Vector2.ZERO, 53, Color("#68b97c"))
				draw_rect(Rect2(Vector2(-43, 5), Vector2(86, 35)), Color("#68b97c"))
				draw_circle(Vector2(-18, -9), 6, BG)
				draw_circle(Vector2(18, -9), 6, BG)
		draw_set_transform(Vector2.ZERO)
		draw_rect(Rect2(Vector2(154, 178), Vector2(128, 8)), Color("#354b4e"))
		draw_rect(Rect2(Vector2(154, 178), Vector2(128.0 * state.battle.enemy_hp / int(state.battle.enemy.hp), 8)), GOLD)
		return
func _encounter_appearance(cell: Vector2i) -> String:
	for encounter: Dictionary in state.current_map().encounters:
		if Vector2i(int(encounter.x), int(encounter.y)) == cell:
			return state.enemies[encounter.enemy].get("appearance", "slime")
	return "slime"

func _draw_map() -> void:
	if not state.healer.is_empty() or state.game_over:
		return
	var rows: Array = state.current_map().rows
	var step := TILE_SIZE
	var origin := Vector2.ZERO
	var font := ThemeDB.fallback_font
	var tile_theme := atlas.theme_for(state.current_map())
	for y in rows.size():
		for x in rows[y].length():
			var cell := Vector2i(x, y)
			var pos := origin + Vector2(cell) * step
			var tile := Rect2(pos, Vector2.ONE * (step - 1))
			var symbol: String = rows[y][x]
			if not tile_theme.is_empty():
				var floor_id: String = tile_theme.floor[(x * 13 + y * 7) % tile_theme.floor.size()]
				_draw_map_sprite(atlas.texture(floor_id), tile)
				if symbol == "#":
					var interior: bool = x > 0 and y > 0 and x < rows[y].length() - 1 and y < rows.size() - 1
					var wall_id: String = tile_theme.get("interior_wall", tile_theme.wall) if interior else tile_theme.wall
					_draw_map_sprite(atlas.texture(wall_id), tile)
				elif symbol == "D":
					_draw_map_sprite(atlas.texture(tile_theme.portal), tile)
				elif symbol == "H":
					_draw_map_sprite(atlas.texture(tile_theme.healer), tile)
				elif symbol == "M" and not state.defeated.has("%s:%d:%d" % [state.map_id, x, y]):
					_draw_map_sprite(atlas.enemy(_encounter_appearance(cell)), tile)
				continue
			map_layer.draw_rect(tile, WALL if symbol == "#" else FLOOR)
			if symbol == "#":
				map_layer.draw_rect(Rect2(pos + Vector2(2, 2), Vector2(step - 5, 3)), Color("#68806a"))
			elif symbol == "D":
				map_layer.draw_rect(tile.grow(-step * 0.14), Color("#b68b54"))
				map_layer.draw_string(font, pos + Vector2(step * 0.18, step * 0.76), "↕", HORIZONTAL_ALIGNMENT_LEFT, -1, int(step * 0.7), BG)
			elif symbol == "H":
				map_layer.draw_rect(tile.grow(-step * 0.1), Color("#e4e9df"))
				map_layer.draw_rect(Rect2(pos + Vector2(step * 0.38, step * 0.20), Vector2(step * 0.18, step * 0.60)), Color("#bd5656"))
				map_layer.draw_rect(Rect2(pos + Vector2(step * 0.17, step * 0.41), Vector2(step * 0.60, step * 0.18)), Color("#bd5656"))
			elif symbol == "M" and not state.defeated.has("%s:%d:%d" % [state.map_id, x, y]):
				map_layer.draw_circle(pos + Vector2.ONE * step * 0.5, step * 0.35, Color("#b5d967"))
			if cell == state.player:
				map_layer.draw_rect(tile.grow(-step * 0.25), Color("#d7e9ff"))
				map_layer.draw_rect(Rect2(pos + Vector2(step * 0.32, step * 0.30), Vector2(step * 0.35, step * 0.15)), Color("#283a50"))
	if not tile_theme.is_empty():
		var base := motion.facing_sprite(atlas.hero_id(state.members[0].class_id), facing)
		var progress := _walk_progress()
		var sprite := motion.walk_sprite(base, progress) if progress < 1.0 else base
		var destination := Rect2((origin + _walk_position() * step).round(), Vector2.ONE * (step - 1))
		_draw_pose(atlas.texture(sprite), destination, motion.pose("walk", progress) if progress < 1.0 else motion.idle_pose(idle_clock), 1, facing == Vector2i.LEFT, map_layer)
	for event: Dictionary in state.current_map().portals:
		var pos := origin + Vector2(int(event.x), int(event.y)) * step
		var target: String = state.maps[event.target_map].name
		map_layer.draw_string(font, pos + Vector2(0, -3), target, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GOLD)

func _draw_map_sprite(texture: Texture2D, destination: Rect2) -> void:
	if texture != null:
		map_layer.draw_texture_rect(texture, destination, false)

func _draw_sprite(texture: Texture2D, destination: Rect2) -> void:
	if texture != null:
		draw_texture_rect(texture, destination, false)

func _draw_pose(texture: Texture2D, destination: Rect2, pose: Dictionary, direction: int = 1, flip: bool = false, canvas: CanvasItem = null) -> void:
	if texture == null:
		return
	if canvas == null:
		canvas = self
	var original_size := destination.size
	destination.position += (Vector2(float(pose.get("x", 0)) * direction, float(pose.get("y", 0))) * original_size / 100.0).round()
	destination.size.y = maxf(1.0, roundf(original_size.y * float(pose.get("scale_y", 100)) / 100.0))
	destination.position.y += original_size.y - destination.size.y
	var tint := Color(pose.get("tint", "#ffffff"))
	tint.a = float(pose.get("alpha", 100)) / 100.0
	if flip:
		canvas.draw_set_transform(destination.position + Vector2(destination.size.x, 0), 0.0, Vector2(-1, 1))
		canvas.draw_texture_rect(texture, Rect2(Vector2.ZERO, destination.size), false, tint)
		canvas.draw_set_transform(Vector2.ZERO)
	else:
		canvas.draw_texture_rect(texture, destination, false, tint)

func _display_hp(index: int) -> int:
	return battle_animation.hp[index] if presentation_battle != null else int(state.members[index].hp)

func _draw_roster() -> void:
	var font := ThemeDB.fallback_font
	var row_height: float = minf(35.0, 156.0 / maxf(1.0, state.members.size()))
	for i in state.members.size():
		var member := state.members[i]
		var y := 37.0 + i * row_height
		var icon_size := minf(30.0, row_height - 2.0)
		_draw_sprite(atlas.hero(member.class_id), Rect2(451, y, icon_size, icon_size))
		var left := 455.0 + icon_size
		var bar_width := 627.0 - left
		var hp := _display_hp(i)
		var ratio := float(hp) / maxf(1.0, float(member.max_hp))
		draw_string(font, Vector2(left, y + 10), "%s %d/%d" % [member.class_name, hp, int(member.max_hp)], HORIZONTAL_ALIGNMENT_LEFT, bar_width, 11, Color("#e9e6d5"))
		draw_rect(Rect2(left, y + 13, bar_width, 4), Color("#152526"))
		draw_rect(Rect2(left, y + 13, bar_width * ratio, 4), Color("#7fc781") if ratio > 0.3 else Color("#d16a55"))

func _draw_battle_art() -> void:
	var theme := atlas.theme_for(state.current_map())
	if not theme.is_empty():
		var floor_texture := atlas.texture(theme.battle_floor)
		for y in 4:
			for x in 9:
				_draw_sprite(floor_texture, Rect2(16 + x * 46, 46 + y * 34, 46, 34))
		for i in 9:
			_draw_sprite(atlas.texture(theme.wall), Rect2(16 + i * 46, 35, 46, 38))
	draw_rect(Rect2(16, 35, 408, 151), Color("#10252b33"), false, 2)
	var battle = presentation_battle if presentation_battle != null else state.battle
	var centers: Dictionary = {-1: Vector2(308, 120)}
	for i in state.members.size():
		var member := state.members[i]
		var column := 0 if member.row == "back" else 1
		var position_in_row := 0
		for j in i:
			if state.members[j].row == member.row:
				position_in_row += 1
		var count_in_row := 0
		for ally: Dictionary in state.members:
			if ally.row == member.row:
				count_in_row += 1
		var size := minf(52.0, 110.0 / maxf(1.0, count_in_row))
		var pos := Vector2(30 + column * 65, 76 + position_in_row * size)
		centers[i] = pos + Vector2.ONE * size * 0.5
		if presentation_battle == null and i == battle.turn:
			draw_rect(Rect2(pos, Vector2.ONE * size), Color("#ffd76c"), false, 2)
		var pose: Dictionary = motion.idle_pose(idle_clock, i * 0.15)
		if presentation_battle != null and battle_animation.actor_is_animating(i):
			pose = battle_animation.actor_pose(i).duplicate()
			if pose.get("alpha", 100) == 0:
				pose["alpha"] = 100
		elif _display_hp(i) == 0:
			pose = {"scale_y": 25, "tint": "#777777"}
		_draw_pose(atlas.hero(member.class_id), Rect2(pos, Vector2.ONE * size), pose)
	var enemy_pose: Dictionary = motion.idle_pose(idle_clock, 0.3)
	var enemy_hp: int = battle.enemy_hp
	if presentation_battle != null:
		enemy_hp = battle_animation.enemy_hp
		if battle_animation.actor_is_animating(-1):
			enemy_pose = battle_animation.actor_pose(-1)
	_draw_pose(atlas.enemy(battle.enemy.get("appearance", "slime")), Rect2(246, 58, 124, 124), enemy_pose, -1)
	if presentation_battle != null:
		_draw_combat_effect(centers)
		_draw_feedback(centers)
	draw_rect(Rect2(244, 178, 128, 7), Color("#152526"))
	draw_rect(Rect2(244, 178, 128.0 * enemy_hp / int(battle.enemy.hp), 7), GOLD)


func _draw_combat_effect(centers: Dictionary) -> void:
	var sample := battle_animation.effect_sample()
	if sample.is_empty():
		return
	var source: Vector2 = centers.get(sample.source, Vector2.ZERO)
	var target: Vector2 = centers.get(sample.target, Vector2.ZERO)
	var center := target
	var size := float(sample.size)
	if sample.stage == "launch":
		if sample.mode == "projectile":
			center = source.lerp(target, sample.progress)
			size *= 0.70
		else:
			center = source
	else:
		size *= lerpf(0.75, 1.0, sample.progress)
	var destination := Rect2((center - Vector2.ONE * size * 0.5).round(), Vector2.ONE * roundf(size))
	_draw_pose(atlas.texture(sample.frame), destination, {}, 1, target.x < source.x and sample.mode == "projectile")


func _draw_feedback(centers: Dictionary) -> void:
	var sample := battle_animation.feedback_sample()
	if sample.is_empty() or sample.delta == 0:
		return
	var center: Vector2 = centers[sample.actor]
	var label := "+%d" % sample.delta if sample.delta > 0 else str(-sample.delta)
	var color := Color("#8ff1aa") if sample.delta > 0 else Color("#fff0bb")
	var font := ThemeDB.fallback_font
	var at := Vector2(center.x - font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x * 0.5, maxf(52.0, center.y - 24.0 - 20.0 * sample.progress))
	draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color("#19212b"))
	draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)
