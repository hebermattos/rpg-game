extends Control
## Language choice before creating a party; labels are supplied in their native languages.

signal selected(locale: String)
signal cancelled

var buttons: Dictionary = {}

func setup(ui: RefCounted, choices: Dictionary) -> void:
	ui.apply_theme(self)
	var bg := ColorRect.new()
	bg.color = ui.color("background")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var heading := Label.new()
	heading.text = ui.text("language_heading")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", ui.font("heading"))
	ui.place(heading, "language_heading")
	add_child(heading)
	var scroll := ScrollContainer.new()
	ui.place(scroll, "language_list")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	scroll.add_child(list)
	for code: String in choices:
		var button := Button.new()
		button.text = choices[code]
		button.custom_minimum_size.y = 58
		ui.style_button(button)
		button.pressed.connect(func() -> void: selected.emit(code))
		list.add_child(button)
		buttons[code] = button
	var back := Button.new()
	back.text = ui.text("menu_back")
	ui.place(back, "language_back")
	ui.style_button(back)
	back.pressed.connect(func() -> void: cancelled.emit())
	add_child(back)
