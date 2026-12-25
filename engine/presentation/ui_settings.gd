extends RefCounted
## Shared presentation configuration and factories for the logical landscape canvas.

const TextCatalog = preload("res://engine/content/text_catalog.gd")
static var defaults: Dictionary = {}
var values: Dictionary = {}
var catalog: RefCounted
var chosen_font: Font
var fullscreen_exploration := true
var exploration_music: Dictionary = {}
var battle_music: Dictionary = {}

func _init(config: Dictionary = {}) -> void:
	if defaults.is_empty():
		var file := FileAccess.open("res://engine/presentation/ui_defaults.json", FileAccess.READ)
		if file != null:
			defaults = JSON.parse_string(file.get_as_text())
	values = defaults.duplicate(true)
	for category in ["colors", "font_sizes", "layout", "metrics"]:
		values[category].merge(config.get(category, {}), true)
	catalog = TextCatalog.new(config)
	fullscreen_exploration = config.get("fullscreen_exploration", true)
	exploration_music = config.get("exploration_music", {})
	battle_music = config.get("battle_music", {})
	chosen_font = ThemeDB.fallback_font
	if config.has("font_family"):
		var system_font := SystemFont.new()
		system_font.font_names = PackedStringArray([config.font_family])
		system_font.fallbacks = [ThemeDB.fallback_font]
		chosen_font = system_font

func text(key: String, args: Array = []) -> String:
	return catalog.text(key, args)

func color(key: String) -> Color:
	return Color(values.colors[key])

func font(key: String) -> int:
	return int(values.font_sizes[key])

func metric(key: String) -> int:
	return int(values.metrics[key])

func rect(key: String) -> Rect2:
	var r: Array = values.layout[key]
	return Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))

func typeface() -> Font:
	return chosen_font

func apply_theme(control: Control) -> void:
	var theme := Theme.new()
	theme.default_font = chosen_font
	theme.default_font_size = font("body")
	theme.set_color("font_color", "Label", color("text"))
	control.theme = theme

func place(control: Control, key: String) -> void:
	var r := rect(key)
	control.position = r.position
	control.size = r.size

func style_button(button: Button) -> void:
	button.add_theme_font_size_override("font_size", font("button"))
	for key: String in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = color("button") if key == "normal" else color("button_" + key)
		style.border_color = color("button_border")
		style.set_border_width_all(metric("button_border"))
		style.set_corner_radius_all(metric("button_radius"))
		button.add_theme_stylebox_override(key, style)

## Preserve readable glyphs while letting the map show through touch controls.
func style_overlay_button(button: Button) -> void:
	style_button(button)
	var opacity := float(metric("control_opacity")) / 100.0
	for key: String in ["normal", "hover", "pressed"]:
		var style := button.get_theme_stylebox(key) as StyleBoxFlat
		style.bg_color.a = opacity if key == "normal" else minf(1.0, opacity + 0.25)
		style.border_color.a = minf(1.0, opacity + 0.25)
	button.add_theme_color_override("font_color", color("text"))
	button.add_theme_color_override("font_hover_color", color("text"))
	button.add_theme_color_override("font_pressed_color", color("text"))
	button.add_theme_color_override("font_outline_color", color("background"))
	button.add_theme_constant_override("outline_size", 4)

static func validate(config: Dictionary) -> Array[String]:
	var errors := TextCatalog.validate(config)
	var base = new()
	for category in ["colors", "font_sizes", "layout", "metrics"]:
		for key: String in config.get(category, {}):
			if not base.values[category].has(key):
				errors.append("Presentation: unknown %s key '%s'" % [category, key])
	var settings = new(config)
	for key: String in settings.values.layout:
		var box: Rect2 = settings.rect(key)
		if box.size.x < 1 or box.size.y < 1 or box.end.x > 640 or box.end.y > 360:
			errors.append("Presentation: layout region '%s' exceeds logical canvas" % key)
	if settings.rect("canvas") != Rect2(0, 0, 640, 360):
		errors.append("Presentation: logical canvas must be 640x360")
	return errors
