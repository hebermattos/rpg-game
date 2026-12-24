extends Control
## Party selection UI; class definitions and formation come from configuration.

signal confirmed(members: Array[Dictionary])

const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const PartyRoster = preload("res://engine/party/party_roster.gd")
var roster := PartyRoster.new()
var atlas := PixelAtlas.new()
var portrait: TextureRect
var selectors: Array[OptionButton] = []
var details: RichTextLabel
var feedback: Label
var suspended := false

func setup(config: Dictionary, title: String, visuals: Dictionary = {}) -> void:
	roster.setup(config)
	atlas.setup(visuals)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var bg := ColorRect.new()
	bg.color = Color("#142124")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var heading := Label.new()
	heading.text = title + "  |  Form your party"
	heading.position = Vector2(20, 10)
	heading.add_theme_font_size_override("font_size", 20)
	add_child(heading)
	var hint := Label.new()
	hint.text = "Choose %d heroes for your adventure." % int(config.size)
	hint.position = Vector2(20, 40)
	hint.add_theme_font_size_override("font_size", 13)
	add_child(hint)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(20, 66)
	scroll.size = Vector2(302, 222)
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
		label.text = "%d  %s" % [slot + 1, "Front" if slot < int(config.front_row_size) else "Back"]
		label.custom_minimum_size.x = 64
		label.add_theme_font_size_override("font_size", 13)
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
	details.position = Vector2(346, 70)
	details.size = Vector2(202 if not visuals.is_empty() else 274, 219)
	details.add_theme_font_size_override("normal_font_size", 14)
	details.bbcode_enabled = false
	add_child(details)
	if not visuals.is_empty():
		portrait = TextureRect.new()
		portrait.position = Vector2(550, 72)
		portrait.size = Vector2(64, 64)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(portrait)

	feedback = Label.new()
	feedback.position = Vector2(20, 300)
	feedback.size = Vector2(400, 40)
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.add_theme_font_size_override("font_size", 12)
	add_child(feedback)
	var start := Button.new()
	start.text = "Begin adventure"
	start.position = Vector2(440, 301)
	start.size = Vector2(180, 45)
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
		feedback.text = "That class is already in your party."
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
	details.push_color(Color("#ffc963"))
	details.add_text(job.name + "\n")
	details.pop()
	details.add_text(job.role + "\n\n")
	for attribute: Dictionary in roster.config.attributes:
		details.add_text("%s: %d / %d\n" % [attribute.label, int(job.attributes[attribute.id]), int(attribute.maximum)])
	details.add_text("\nStarting skills\n")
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

