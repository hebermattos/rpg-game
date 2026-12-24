extends Control
## Party selection UI; class definitions and formation come from configuration.

signal confirmed(members: Array[Dictionary])

const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const PartyRoster = preload("res://engine/party/party_roster.gd")
var ui: UiSettings = UiSettings.new()
var roster := PartyRoster.new()
var atlas := PixelAtlas.new()
var portrait: TextureRect
var selectors: Array[OptionButton] = []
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
	add_child(hint)

	var scroll := ScrollContainer.new()
	ui.place(scroll, "party_list")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	scroll.add_child(list)
	for slot in roster.choices.size():
		var line := HBoxContainer.new()
		list.add_child(line)
		var label := Label.new()
		label.text = "%d  %s" % [slot + 1, ui.text("front") if slot < int(config.front_row_size) else ui.text("back")]
		label.custom_minimum_size.x = 64
		label.add_theme_font_size_override("font_size", ui.font("body"))
		line.add_child(label)
		var selector := OptionButton.new()
		selector.custom_minimum_size = Vector2(218, 43)
		selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for job: Dictionary in config.classes:
			selector.add_item(job.name)
			selector.set_item_metadata(selector.item_count - 1, job.id)
			if job.id == roster.choices[slot]:
				selector.select(selector.item_count - 1)
		selector.item_selected.connect(_select.bind(slot))
		selector.focus_entered.connect(_show_slot.bind(slot))
		line.add_child(selector)
		selectors.append(selector)

	details = RichTextLabel.new()
	ui.place(details, "party_details" if not visuals.is_empty() else "party_details_no_art")
	details.add_theme_font_size_override("normal_font_size", ui.font("details"))
	details.bbcode_enabled = false
	add_child(details)
	if not visuals.is_empty():
		portrait = TextureRect.new()
		ui.place(portrait, "party_portrait")
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(portrait)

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
	_show_slot(slot)

func _show_slot(slot: int) -> void:
	if details == null:
		return
	var job: Dictionary = roster.classes_by_id[roster.choices[slot]]
	if portrait != null:
		portrait.texture = atlas.hero(job.id)
	details.clear()
	details.push_color(ui.color("accent"))
	details.add_text(job.name + "\n")
	details.pop()
	details.add_text(job.role + "\n\n")
	for attribute: Dictionary in roster.config.attributes:
		details.add_text("%s: %d / %d\n" % [attribute.label, int(job.attributes[attribute.id]), int(attribute.maximum)])
	details.add_text("\n" + ui.text("starting_skills") + "\n")
	var skill_names: Array[String] = []
	for skill: Dictionary in job.skills:
		skill_names.append(skill.name)
	details.add_text(", ".join(skill_names))

func _confirm() -> void:
	if not suspended:
		confirmed.emit(roster.snapshot())

func set_suspended(value: bool) -> void:
	suspended = value
	if value:
		for selector in selectors:
			selector.get_popup().hide()
			selector.release_focus()

