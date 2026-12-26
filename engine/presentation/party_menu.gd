extends Control
## Party overview and navigation. Runtime character changes stay in AdventureState.

const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const Progression = preload("res://engine/party/progression.gd")
const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")

var member_buttons: Array[Button] = []

func setup(state: RefCounted, ui: UiSettings, atlas: PixelAtlas, select_member: Callable, close_menu: Callable, save_game: Callable, return_title: Callable, exit_game: Callable = Callable()) -> void:
	var gold := Label.new()
	gold.text = ui.text("gold", [state.gold])
	gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ui.place(gold, "party_menu_gold")
	add_child(gold)
	var scroll := ScrollContainer.new()
	ui.place(scroll, "party_menu_list")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	for index in state.members.size():
		_add_member(grid, state.members[index], index, state.config.get("progression", {}), ui, atlas, select_member)
	var feedback := Label.new()
	feedback.text = state.message
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui.place(feedback, "party_menu_feedback")
	add_child(feedback)
	if save_game.is_valid():
		_button(ui, "save_game", "party_menu_save", save_game)
	if return_title.is_valid():
		_button(ui, "return_title", "party_menu_title", return_title)
	if exit_game.is_valid():
		_button(ui, "exit_game", "party_menu_exit", exit_game)
	_button(ui, "menu_close", "party_menu_close", close_menu)

func _add_member(grid: GridContainer, member: Dictionary, index: int, progression: Dictionary, ui: UiSettings, atlas: PixelAtlas, select_member: Callable) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 108)
	var style := StyleBoxFlat.new()
	style.bg_color = ui.color("sidebar")
	style.border_color = ui.color("button_border")
	style.set_border_width_all(1)
	style.set_corner_radius_all(ui.metric("button_radius"))
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	card.add_theme_stylebox_override("panel", style)
	grid.add_child(card)
	# The button fills the card; its display-only children pass touches through.
	var button := Button.new()
	button.flat = true
	button.tooltip_text = ui.text("party_menu_details")
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(select_member.bind(index))
	card.add_child(button)
	member_buttons.append(button)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var texture := atlas.hero(member.class_id)
	if texture != null:
		var portrait := TextureRect.new()
		portrait.texture = texture
		portrait.custom_minimum_size = Vector2(56, 56)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(portrait)
	var details := VBoxContainer.new()
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 2)
	row.add_child(details)
	var name_label := _label(details, ui.text("party_menu_member", [index + 1, member.class_name]))
	name_label.add_theme_color_override("font_color", ui.color("accent"))
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var info := ui.text("member_level", [int(member.level)]) + "  |  " + ui.text(member.get("row", "front"))
	if not progression.is_empty():
		var xp := ui.text("max_level") if int(member.level) >= int(progression.max_level) else ui.text("member_xp", [int(member.xp), Progression.threshold(int(member.level) + 1, progression)])
		info += "  |  " + xp
	var level_label := _label(details, info)
	level_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var resources := ui.text("party_menu_hp", [int(member.hp), int(member.max_hp)])
	if member.has("mp"):
		resources += "  |  " + ui.text("party_menu_mp", [int(member.mp), int(member.max_mp)])
	var resource_label := _label(details, resources)
	resource_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if int(member.hp) <= 0:
		resource_label.add_theme_color_override("font_color", ui.color("hp_low"))
	var select_label := _label(details, ui.text("party_menu_details") + " ›")
	select_label.add_theme_color_override("font_color", ui.color("accent"))

func _label(parent: Control, value: String) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _button(ui: UiSettings, key: String, region: String, action: Callable) -> void:
	var button := Button.new()
	button.text = ui.text(key)
	button.focus_mode = Control.FOCUS_NONE
	ui.place(button, region)
	ui.style_button(button)
	button.pressed.connect(action)
	add_child(button)
