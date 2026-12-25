extends Control
## Touch overlay, repeat timing and responsive button anchoring.

signal movement_requested(direction: Vector2i)
signal action_requested
signal menu_requested

const UiSettings = preload("res://engine/presentation/ui_settings.gd")
var ui: UiSettings
var buttons: Dictionary = {}
var held_direction := Vector2i.ZERO
var repeat_timer: Timer
var repeat_interval := 0.16
var suspended := false

func setup(settings: UiSettings, walk_duration: float) -> void:
	ui = settings
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	repeat_interval = maxf(0.16, walk_duration)
	repeat_timer = Timer.new()
	repeat_timer.one_shot = true
	repeat_timer.timeout.connect(repeat_move)
	add_child(repeat_timer)
	_direction_button("↑", "up", Vector2i.UP)
	_direction_button("←", "left", Vector2i.LEFT)
	_direction_button("↓", "down", Vector2i.DOWN)
	_direction_button("→", "right", Vector2i.RIGHT)
	_button("menu", ui.text("explore_menu"), "equipment_menu", func(): menu_requested.emit())
	_button("action", ui.text("explore_action"), "action", func(): action_requested.emit())

func _button(key: String, title: String, default_region: String, action: Callable) -> Button:
	var region := ui.rect("explore_" + key if ui.fullscreen_exploration else default_region)
	var button := Button.new()
	button.text = title
	button.position = region.position
	button.size = region.size
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	ui.style_button(button)
	add_child(button)
	if ui.fullscreen_exploration:
		ui.style_overlay_button(button)
	buttons[key] = button
	return button

func _direction_button(title: String, key: String, direction: Vector2i) -> void:
	var button := _button(key, title, key, func(): movement_requested.emit(direction))
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.add_theme_font_size_override("font_size", ui.font("direction"))
	button.button_down.connect(start_repeat.bind(direction))
	button.button_up.connect(release_repeat.bind(direction))

func start_repeat(direction: Vector2i) -> void:
	if suspended or not visible:
		return
	held_direction = direction
	repeat_timer.start(0.28)

func release_repeat(direction: Vector2i) -> void:
	if held_direction == direction:
		stop_repeat()

func stop_repeat() -> void:
	held_direction = Vector2i.ZERO
	if repeat_timer != null:
		repeat_timer.stop()

func repeat_move() -> void:
	if suspended or not visible or held_direction == Vector2i.ZERO:
		stop_repeat()
		return
	movement_requested.emit(held_direction)
	if held_direction != Vector2i.ZERO and visible:
		repeat_timer.start(repeat_interval)

func resize_overlay(map_region: Rect2) -> void:
	for key: String in buttons:
		var button: Button = buttons[key]
		var layout := ui.rect("explore_" + key)
		if key == "action":
			button.position = Vector2(map_region.position.x, map_region.end.y) + layout.position - Vector2(0, 360)
		else:
			var offset := layout.position - Vector2(640, 0)
			if key != "menu":
				offset.y -= 360
			button.position = Vector2(map_region.end.x, map_region.position.y if key == "menu" else map_region.end.y) + offset
		button.size = layout.size
