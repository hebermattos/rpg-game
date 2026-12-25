extends PanelContainer
## Reusable, centered dialogue surface. Choices are supplied by the caller.

const UiSettings = preload("res://engine/presentation/ui_settings.gd")
var ui: UiSettings
var content: VBoxContainer

func setup(settings: UiSettings, layout_key: String = "dialogue") -> void:
	ui = settings
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = ui.color("dialogue_background")
	style.border_color = ui.color("dialogue_border")
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	add_theme_stylebox_override("panel", style)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	add_child(content)
	ui.place(self, layout_key)
	queue_redraw()

func _draw() -> void:
	if ui == null:
		return
	var center := size.x * 0.5
	# Draw a short speech-balloon tail beyond the bottom edge.
	draw_colored_polygon(PackedVector2Array([Vector2(center - 12, size.y - 1), Vector2(center + 12, size.y - 1), Vector2(center, size.y + 12)]), ui.color("dialogue_border"))
	draw_colored_polygon(PackedVector2Array([Vector2(center - 8, size.y - 3), Vector2(center + 8, size.y - 3), Vector2(center, size.y + 8)]), ui.color("dialogue_background"))

func add_message(value: String, expand: bool = false) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", ui.font("dialogue"))
	label.add_theme_color_override("font_color", ui.color("dialogue_text"))
	if expand:
		label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(label)
	return label

func add_choice(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 42
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", ui.font("button"))
	for key: String in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = ui.color("dialogue_background") if key == "normal" else ui.color("button_pressed")
		style.border_color = ui.color("dialogue_border")
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		button.add_theme_stylebox_override(key, style)
	# Keyboard focus is visible, but no choice is automatically selected.
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = ui.color("dialogue_text")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(4)
	button.add_theme_stylebox_override("focus", focus)
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, ui.color("dialogue_text"))
	button.pressed.connect(action)
	parent.add_child(button)
	return button
