extends Control
## Minimal reusable tile renderer and input adapter.

const GridWorld = preload("res://engine/world/grid_world.gd")
const BACKGROUND := Color("#142124")
const FLOOR := Color("#415b48")
const WALL := Color("#697d67")
const GOLD := Color("#ffc963")
const PLAYER := Color("#d7e9ff")

var world := GridWorld.new()
var status: Label
var objective: Label

func setup(rows: Array, title: String, members: Array = []) -> void:
	world.setup(rows)
	var heading := Label.new()
	heading.text = title
	heading.position = Vector2(20, 8)
	heading.add_theme_font_size_override("font_size", 21)
	add_child(heading)
	objective = Label.new()
	objective.position = Vector2(20, 38)
	objective.add_theme_font_size_override("font_size", 13)
	add_child(objective)
	status = Label.new()
	status.position = Vector2(20, 325)
	status.add_theme_font_size_override("font_size", 13)
	add_child(status)

	_add_button("↑", Vector2(521, 110), Vector2i.UP)
	_add_button("←", Vector2(469, 162), Vector2i.LEFT)
	_add_button("↓", Vector2(521, 162), Vector2i.DOWN)
	_add_button("→", Vector2(573, 162), Vector2i.RIGHT)
	var restart := Button.new()
	restart.text = "Restart"
	restart.position = Vector2(481, 230)
	restart.size = Vector2(132, 40)
	restart.focus_mode = Control.FOCUS_NONE
	restart.pressed.connect(_restart)
	add_child(restart)
	if not members.is_empty():
		var party_label := Label.new()
		party_label.text = "Party (%d)" % members.size()
		party_label.position = Vector2(469, 70)
		party_label.add_theme_font_size_override("font_size", 14)
		add_child(party_label)
		var roster_label := Label.new()
		var names: Array[String] = []
		for member: Dictionary in members:
			names.append(member.class_name)
		roster_label.text = " • ".join(names)
		roster_label.position = Vector2(469, 274)
		roster_label.size = Vector2(151, 72)
		roster_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		roster_label.add_theme_font_size_override("font_size", 12)
		add_child(roster_label)
	_refresh()

func _add_button(label: String, at: Vector2, direction: Vector2i) -> void:
	var button := Button.new()
	button.text = label
	button.position = at
	button.size = Vector2(48, 48)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 22)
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
		objective.text = "Quest complete!"
		status.text = "You escaped with the relic. Restart to play again."
	elif world.collected:
		objective.text = "Relic recovered — reach the glowing exit."
		status.text = "Arrow keys / WASD or on-screen controls"
	else:
		objective.text = "Find the golden relic, then reach the exit."
		status.text = "Arrow keys / WASD or on-screen controls"
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(640, 360)), BACKGROUND)
	if world.rows.is_empty():
		return
	var width: int = world.rows[0].length()
	var height: int = world.rows.size()
	var step: float = floor(min(420.0 / width, 245.0 / height))
	var origin := Vector2(20, 68)
	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			var pos := origin + Vector2(cell) * step
			var tile := Rect2(pos, Vector2.ONE * (step - 1))
			draw_rect(tile, WALL if world.tile_at(cell) == "#" else FLOOR)
			if world.tile_at(cell) == "#":
				draw_rect(Rect2(pos + Vector2(2, 2), Vector2(step - 5, 3)), Color("#879481"))
			if cell == world.exit:
				draw_rect(tile.grow(-step * 0.2), Color("#a4e892") if world.collected else Color("#8292a4"))
			if cell == world.treasure and not world.collected:
				var center := pos + Vector2.ONE * step / 2
				draw_colored_polygon(PackedVector2Array([center + Vector2(0, -step * 0.34),
					center + Vector2(step * 0.28, 0), center + Vector2(0, step * 0.34),
					center + Vector2(-step * 0.28, 0)]), GOLD)
			if cell == world.player:
				var center := pos + Vector2.ONE * step / 2
				draw_rect(Rect2(center + Vector2(-step * 0.25, -step * 0.33),
					Vector2(step * 0.5, step * 0.65)), PLAYER)
				draw_rect(Rect2(center + Vector2(-step * 0.18, -step * 0.25),
					Vector2(step * 0.36, step * 0.2)), Color("#283a50"))
