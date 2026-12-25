extends Control
## Package-configurable title screen with a safe no-art fallback.

signal new_game
signal load_game

const Chiptune = preload("res://engine/presentation/chiptune.gd")
static var cached_score: Dictionary = {}
static var cached_music: AudioStreamWAV

var suspended := false
var feedback: Label
var start_button: Button
var load_button: Button

func setup(title: String, ui: RefCounted, art: Texture2D, has_save: bool, music: Dictionary = {}) -> void:
	ui.apply_theme(self)
	if not music.is_empty():
		if cached_music == null or cached_score != music:
			cached_music = Chiptune.render(music)
			cached_score = music.duplicate(true)
		if cached_music != null:
			var player := AudioStreamPlayer.new()
			player.stream = cached_music
			player.volume_db = float(music.get("volume_db", -15))
			add_child(player)
			player.play()
	var background := ColorRect.new()
	background.color = ui.color("background")
	background.size = Vector2(640, 360)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	if art != null:
		var image := TextureRect.new()
		image.texture = art
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		image.size = Vector2(640, 360)
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(image)
	var heading := Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", ui.font("title"))
	heading.add_theme_color_override("font_color", ui.color("accent"))
	heading.add_theme_color_override("font_outline_color", ui.color("background"))
	heading.add_theme_constant_override("outline_size", 6)
	ui.place(heading, "title_heading")
	add_child(heading)
	start_button = _button(ui, "new_game", "title_new", func():
		if not suspended:
			new_game.emit()
	)
	load_button = _button(ui, "load_game", "title_load", func():
		if not suspended:
			load_game.emit()
	)
	load_button.disabled = not has_save
	feedback = Label.new()
	feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.add_theme_color_override("font_outline_color", ui.color("background"))
	feedback.add_theme_constant_override("outline_size", 4)
	ui.place(feedback, "title_feedback")
	add_child(feedback)

func _button(ui: RefCounted, key: String, region: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = ui.text(key)
	ui.place(button, region)
	ui.style_button(button)
	button.pressed.connect(callback)
	add_child(button)
	return button

func set_suspended(value: bool) -> void:
	suspended = value
