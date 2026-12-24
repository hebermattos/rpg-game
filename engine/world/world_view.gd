extends Control
## Minimal reusable tile renderer and input adapter.

const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const GridWorld = preload("res://engine/world/grid_world.gd")

var ui: UiSettings = UiSettings.new()
var world := GridWorld.new()
var status: Label
var objective: Label

func setup(rows: Array, title: String, members: Array = [], settings: UiSettings = null) -> void:
	if settings != null:
		ui = settings
	ui.apply_theme(self)
	world.setup(rows)
	var heading := Label.new()
	heading.text = title
	ui.place(heading, "world_heading")
	heading.add_theme_font_size_override("font_size", ui.font("legacy_heading"))
	add_child(heading)
	objective = Label.new()
	ui.place(objective, "world_objective")
	objective.add_theme_font_size_override("font_size", ui.font("body"))
	add_child(objective)
	status = Label.new()
	ui.place(status, "world_status")
	status.add_theme_font_size_override("font_size", ui.font("body"))
	add_child(status)

	_add_button("↑", "world_up", Vector2i.UP)
	_add_button("←", "world_left", Vector2i.LEFT)
	_add_button("↓", "world_down", Vector2i.DOWN)
	_add_button("→", "world_right", Vector2i.RIGHT)
	var restart := Button.new()
	restart.text = ui.text("restart")
	ui.place(restart, "world_restart")
	restart.focus_mode = Control.FOCUS_NONE
	restart.pressed.connect(_restart)
	add_child(restart)
	if not members.is_empty():
		var party_label := Label.new()
		party_label.text = ui.text("party_count", [members.size()])
		ui.place(party_label, "world_party")
		party_label.add_theme_font_size_override("font_size", ui.font("details"))
		add_child(party_label)
		var roster_label := Label.new()
		var names: Array[String] = []
		for member: Dictionary in members:
			names.append(member.class_name)
		roster_label.text = " • ".join(names)
		ui.place(roster_label, "world_roster")
		roster_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		roster_label.add_theme_font_size_override("font_size", ui.font("portal"))
		add_child(roster_label)
	_refresh()

func _add_button(label: String, region: String, direction: Vector2i) -> void:
	var button := Button.new()
	button.text = label
	ui.place(button, region)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", ui.font("legacy_direction"))
	button.pressed.connect(_move.bind(direction))
	add_child(button)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	match event.keycode:
		KEY_UP, KEY_W: _move(Vector2i.UP)
		KEY_DOWN, KEY_S: _move(Vector2i.DOWN)
		KEY_LEFT, KEY_A: _move(Vector2i.LEFT)
		KEY_RIGHT, KEY_D: _move(Vector2i.RIGHT)
		KEY_R: _restart()
		_: return
	get_viewport().set_input_as_handled()

func _move(direction: Vector2i) -> void:
	world.move(direction)
	_refresh()

func _restart() -> void:
	world.reset()
	_refresh()

func _refresh() -> void:
	if world.completed:
		objective.text = ui.text("quest_complete")
		status.text = ui.text("quest_escaped")
	elif world.collected:
		objective.text = ui.text("relic_recovered")
		status.text = ui.text("controls_hint")
	else:
		objective.text = ui.text("quest_objective")
		status.text = ui.text("controls_hint")
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(640, 360)), ui.color("background"))
	if world.rows.is_empty():
		return
	var width: int = world.rows[0].length()
	var height: int = world.rows.size()
	var step: float = floor(min(ui.rect("world_map").size.x / width, ui.rect("world_map").size.y / height))
	var origin := ui.rect("world_map").position
	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			var pos := origin + Vector2(cell) * step
			var tile := Rect2(pos, Vector2.ONE * (step - 1))
			draw_rect(tile, ui.color("legacy_wall") if world.tile_at(cell) == "#" else ui.color("legacy_floor"))
			if world.tile_at(cell) == "#":
				draw_rect(Rect2(pos + Vector2(2, 2), Vector2(step - 5, 3)), Color("#879481"))
			if cell == world.exit:
				draw_rect(tile.grow(-step * 0.2), Color("#a4e892") if world.collected else Color("#8292a4"))
			if cell == world.treasure and not world.collected:
				var center := pos + Vector2.ONE * step / 2
				draw_colored_polygon(PackedVector2Array([center + Vector2(0, -step * 0.34),
					center + Vector2(step * 0.28, 0), center + Vector2(0, step * 0.34),
					center + Vector2(-step * 0.28, 0)]), ui.color("accent"))
			if cell == world.player:
				var center := pos + Vector2.ONE * step / 2
				draw_rect(Rect2(center + Vector2(-step * 0.25, -step * 0.33),
					Vector2(step * 0.5, step * 0.65)), ui.color("legacy_player"))
				draw_rect(Rect2(center + Vector2(-step * 0.18, -step * 0.25),
					Vector2(step * 0.36, step * 0.2)), Color("#283a50"))
