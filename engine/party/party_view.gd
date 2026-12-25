extends Control
## Party selection UI; class definitions, skills and formation come from configuration.

signal confirmed(members: Array[Dictionary])
signal back_requested

const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const PartyRoster = preload("res://engine/party/party_roster.gd")
const SkillDetails = preload("res://engine/presentation/skill_details.gd")
var ui: UiSettings = UiSettings.new()
var roster := PartyRoster.new()
var atlas := PixelAtlas.new()
var selectors: Array[OptionButton] = []
var cards: Array[PanelContainer] = []
var slot_buttons: Array[Button] = []
var details: RichTextLabel
var feedback: Label
var suspended := false

func setup(config: Dictionary, title: String, visuals: Dictionary = {}, settings: UiSettings = null, shared_atlas: PixelAtlas = null) -> void:
	if settings != null:
		ui = settings
	ui.apply_theme(self)
	roster.setup(config)
	if shared_atlas != null:
		atlas = shared_atlas
	else:
		atlas.setup(visuals)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var bg := ColorRect.new()
	bg.color = ui.color("background")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var heading := Label.new()
	heading.text = ui.text("party_heading", [title])
	ui.place(heading, "party_heading")
	heading.add_theme_font_size_override("font_size", ui.font("heading"))
	add_child(heading)
	var hint := Label.new()
	hint.text = ui.text("party_hint", [int(config.size)])
	ui.place(hint, "party_hint")
	hint.add_theme_font_size_override("font_size", ui.font("body"))
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(hint)

	var scroll := ScrollContainer.new()
	ui.place(scroll, "party_list")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	for slot in roster.choices.size():
		_add_card(list, slot, config)

	var panel := Panel.new()
	ui.place(panel, "party_details_no_art")
	panel.add_theme_stylebox_override("panel", _card_style(false))
	add_child(panel)
	details = RichTextLabel.new()
	details.position = panel.position + Vector2(10, 6)
	details.size = panel.size - Vector2(20, 12)
	details.add_theme_font_size_override("normal_font_size", ui.font("details"))
	details.bbcode_enabled = false
	details.scroll_active = true
	add_child(details)

	feedback = Label.new()
	ui.place(feedback, "party_feedback")
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.add_theme_font_size_override("font_size", ui.font("portal"))
	add_child(feedback)
	var start := Button.new()
	start.text = ui.text("begin")
	ui.place(start, "party_start")
	ui.style_button(start)
	start.pressed.connect(_confirm)
	add_child(start)
	_show_slot(0)

func _card_style(active: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = ui.color("sidebar")
	style.border_color = ui.color("accent" if active else "button_border")
	style.set_border_width_all(2 if active else 1)
	style.set_corner_radius_all(ui.metric("button_radius"))
	style.content_margin_left = 5
	style.content_margin_right = 5
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	return style

func _add_card(list: VBoxContainer, slot: int, config: Dictionary) -> void:
	var card := PanelContainer.new()
	card.custom_minimum_size.y = 51
	card.add_theme_stylebox_override("panel", _card_style(false))
	list.add_child(card)
	cards.append(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	card.add_child(row)
	var inspect := Button.new()
	inspect.custom_minimum_size = Vector2(44, 44)
	inspect.expand_icon = true
	inspect.icon = atlas.hero(roster.choices[slot])
	if inspect.icon == null:
		inspect.text = str(slot + 1)
	ui.style_button(inspect)
	inspect.pressed.connect(_show_slot.bind(slot))
	row.add_child(inspect)
	slot_buttons.append(inspect)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	var label := Label.new()
	label.text = ui.text("party_slot", [slot + 1, ui.text("front" if slot < int(config.front_row_size) else "back")])
	label.add_theme_font_size_override("font_size", ui.font("small"))
	column.add_child(label)
	var selector := OptionButton.new()
	selector.custom_minimum_size.y = 28
	selector.fit_to_longest_item = false
	selector.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	selector.add_theme_font_size_override("font_size", ui.font("body"))
	for job: Dictionary in config.classes:
		selector.add_item(job.name)
		selector.set_item_metadata(selector.item_count - 1, job.id)
		if job.id == roster.choices[slot]:
			selector.select(selector.item_count - 1)
	selector.item_selected.connect(_select.bind(slot))
	selector.pressed.connect(_show_slot.bind(slot))
	selector.focus_entered.connect(_show_slot.bind(slot))
	column.add_child(selector)
	selectors.append(selector)

func enable_back() -> void:
	var button := Button.new()
	button.text = ui.text("menu_back")
	ui.place(button, "party_back")
	ui.style_button(button)
	button.pressed.connect(func() -> void:
		if not suspended:
			back_requested.emit())
	add_child(button)

func _select(index: int, slot: int) -> void:
	if suspended:
		return
	var selector := selectors[slot]
	var id: String = selector.get_item_metadata(index)
	if not roster.select_class(slot, id):
		for item in selector.item_count:
			if selector.get_item_metadata(item) == roster.choices[slot]:
				selector.select(item)
		feedback.text = ui.text("duplicate_class")
	else:
		feedback.text = ""
		slot_buttons[slot].icon = atlas.hero(id)
	_show_slot(slot)

func _accent_line(value: String) -> void:
	details.push_color(ui.color("accent"))
	details.add_text(value + "\n")
	details.pop()

func _show_slot(slot: int) -> void:
	if suspended or details == null:
		return
	for i in cards.size():
		cards[i].add_theme_stylebox_override("panel", _card_style(i == slot))
	var job: Dictionary = roster.classes_by_id[roster.choices[slot]]
	details.clear()
	_accent_line(ui.text("party_formation_heading"))
	details.add_text(ui.text("party_formation_help") + "\n\n")
	_accent_line(job.name)
	details.add_text(job.role + "\n\n")
	_accent_line(ui.text("party_attributes"))
	var labels := {}
	var stats := PackedStringArray()
	for attribute: Dictionary in roster.config.attributes:
		labels[attribute.id] = attribute.label
		stats.append("%s %d" % [attribute.label, int(job.attributes[attribute.id])])
	for i in range(0, stats.size(), 2):
		details.add_text(stats[i] + ("   |   " + stats[i + 1] if i + 1 < stats.size() else "") + "\n")
	details.add_text("\n")
	_accent_line(ui.text("party_all_skills"))
	for skill: Dictionary in job.skills:
		_accent_line(skill.name)
		details.add_text(SkillDetails.describe(skill, ui, labels) + "\n\n")
	details.scroll_to_line(0)

func _confirm() -> void:
	if not suspended:
		confirmed.emit(roster.snapshot())

func set_suspended(value: bool) -> void:
	suspended = value
	if value:
		for selector in selectors:
			selector.get_popup().hide()
			selector.release_focus()
