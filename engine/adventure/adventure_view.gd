extends Control
## Touch-friendly presentation for the map, healer and turn-based encounter.

const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const AdventureState = preload("res://engine/adventure/adventure_state.gd")
const BG := Color("#142124")
const FLOOR := Color("#526f48")
const WALL := Color("#374c3b")
const GOLD := Color("#ffc963")

var state := AdventureState.new()
var atlas := PixelAtlas.new()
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
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	header = _label("", Vector2(16, 6), 20, Vector2(450, 26))
	status = _label("", Vector2(16, 306), 13, Vector2(418, 50))
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	roster = _label("", Vector2(452, 8), 13, Vector2(180, 190))
	controls = Control.new()
	add_child(controls)
	_button(controls, "↑", Vector2(518, 212), Vector2(48, 48), _move.bind(Vector2i.UP))
	_button(controls, "←", Vector2(468, 262), Vector2(48, 48), _move.bind(Vector2i.LEFT))
	_button(controls, "↓", Vector2(518, 262), Vector2(48, 48), _move.bind(Vector2i.DOWN))
	_button(controls, "→", Vector2(568, 262), Vector2(48, 48), _move.bind(Vector2i.RIGHT))
	_refresh()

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
	if state.game_over or state.battle != null or not state.healer.is_empty():
		return
	match event.keycode:
		KEY_UP, KEY_W: _move(Vector2i.UP)
		KEY_DOWN, KEY_S: _move(Vector2i.DOWN)
		KEY_LEFT, KEY_A: _move(Vector2i.LEFT)
		KEY_RIGHT, KEY_D: _move(Vector2i.RIGHT)
		_: return
	get_viewport().set_input_as_handled()

func _move(direction: Vector2i) -> void:
	if state.move(direction):
		_refresh()

func _heal(slot: int) -> void:
	state.heal(slot)
	_refresh()

func _close_healer() -> void:
	state.close_healer()
	_refresh()

func _combat(command: String) -> void:
	state.combat_action(command)
	_refresh()

func _restart() -> void:
	state.setup(initial_config, initial_party)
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
	if modal:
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
			_button(panel, "Attack", Vector2(26, 236), Vector2(192, 48), _combat.bind("attack"))
			_button(panel, "Defend", Vector2(231, 236), Vector2(192, 48), _combat.bind("defend"))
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
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(640, 360)), BG)
	if state.maps.is_empty():
		return
	draw_rect(Rect2(Vector2(442, 0), Vector2(198, 360)), Color("#203238"))
	if not atlas.textures.is_empty():
		_draw_roster()
	if state.battle != null and not atlas.textures.is_empty():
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
	if not state.healer.is_empty() or state.game_over:
		return
	var rows: Array = state.current_map().rows
	var step: float = floor(min(420.0 / rows[0].length(), 258.0 / rows.size()))
	var origin := Vector2(16, 38)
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
				_draw_sprite(atlas.texture(floor_id), tile)
				if symbol == "#":
					var interior: bool = x > 0 and y > 0 and x < rows[y].length() - 1 and y < rows.size() - 1
					var wall_id: String = tile_theme.get("interior_wall", tile_theme.wall) if interior else tile_theme.wall
					_draw_sprite(atlas.texture(wall_id), tile)
				elif symbol == "D":
					_draw_sprite(atlas.texture(tile_theme.portal), tile)
				elif symbol == "H":
					_draw_sprite(atlas.texture(tile_theme.healer), tile)
				elif symbol == "M" and not state.defeated.has("%s:%d:%d" % [state.map_id, x, y]):
					_draw_sprite(atlas.enemy("slime"), tile)
				if cell == state.player:
					_draw_sprite(atlas.hero(state.members[0].class_id), tile)
				continue
			draw_rect(tile, WALL if symbol == "#" else FLOOR)
			if symbol == "#":
				draw_rect(Rect2(pos + Vector2(2, 2), Vector2(step - 5, 3)), Color("#68806a"))
			elif symbol == "D":
				draw_rect(tile.grow(-step * 0.14), Color("#b68b54"))
				draw_string(font, pos + Vector2(step * 0.18, step * 0.76), "↕", HORIZONTAL_ALIGNMENT_LEFT, -1, int(step * 0.7), BG)
			elif symbol == "H":
				draw_rect(tile.grow(-step * 0.1), Color("#e4e9df"))
				draw_rect(Rect2(pos + Vector2(step * 0.38, step * 0.20), Vector2(step * 0.18, step * 0.60)), Color("#bd5656"))
				draw_rect(Rect2(pos + Vector2(step * 0.17, step * 0.41), Vector2(step * 0.60, step * 0.18)), Color("#bd5656"))
			elif symbol == "M" and not state.defeated.has("%s:%d:%d" % [state.map_id, x, y]):
				draw_circle(pos + Vector2.ONE * step * 0.5, step * 0.35, Color("#b5d967"))
			if cell == state.player:
				draw_rect(tile.grow(-step * 0.25), Color("#d7e9ff"))
				draw_rect(Rect2(pos + Vector2(step * 0.32, step * 0.30), Vector2(step * 0.35, step * 0.15)), Color("#283a50"))
	for event: Dictionary in state.current_map().portals:
		var pos := origin + Vector2(int(event.x), int(event.y)) * step
		var target: String = state.maps[event.target_map].name
		draw_string(font, pos + Vector2(0, -3), target, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GOLD)

func _draw_sprite(texture: Texture2D, destination: Rect2) -> void:
	if texture != null:
		draw_texture_rect(texture, destination, false)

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
		var ratio := float(member.hp) / maxf(1.0, float(member.max_hp))
		draw_string(font, Vector2(left, y + 10), "%s %d/%d" % [member.class_name, int(member.hp), int(member.max_hp)], HORIZONTAL_ALIGNMENT_LEFT, bar_width, 11, Color("#e9e6d5"))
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
	var battle = state.battle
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
		if i == battle.turn:
			draw_rect(Rect2(pos, Vector2.ONE * size), Color("#ffd76c"), false, 2)
		var texture := atlas.hero(member.class_id)
		if texture != null:
			draw_texture_rect(texture, Rect2(pos, Vector2.ONE * size), false, Color.WHITE if member.hp > 0 else Color("#777777"))
	_draw_sprite(atlas.enemy(battle.enemy.get("appearance", "slime")), Rect2(246, 58, 124, 124))
	draw_rect(Rect2(244, 178, 128, 7), Color("#152526"))
	draw_rect(Rect2(244, 178, 128.0 * battle.enemy_hp / int(battle.enemy.hp), 7), GOLD)
