extends RefCounted
## Stateless sidebar drawing, kept separate from exploration input and navigation.

const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const Progression = preload("res://engine/party/progression.gd")

static func _xp_text(member: Dictionary, config: Dictionary, ui: UiSettings) -> String:
	var rules: Dictionary = config.get("progression", {})
	if int(member.level) >= int(rules.max_level):
		return ui.text("max_level")
	return ui.text("member_xp", [member.xp, Progression.threshold(int(member.level) + 1, rules)])

static func draw(canvas: Control, state: RefCounted, ui: UiSettings, atlas: PixelAtlas, animated_hp: Array) -> void:
	var font: Font = ui.typeface()
	var region := ui.rect("roster")
	var row_height: float = minf(35.0, 156.0 / maxf(1.0, state.members.size()))
	for i in state.members.size():
		var member: Dictionary = state.members[i]
		var y: float = region.position.y + 29.0 + i * row_height
		var icon_size := minf(30.0, row_height - 2.0)
		var texture: Texture2D = atlas.hero(member.class_id)
		if texture != null:
			canvas.draw_texture_rect(texture, Rect2(region.position.x - 1.0, y, icon_size, icon_size), false)
		var left := region.position.x + 3.0 + icon_size
		var bar_width := region.end.x - 5.0 - left
		var hp := int(animated_hp[i]) if i < animated_hp.size() else int(member.hp)
		var ratio := float(hp) / maxf(1.0, float(member.max_hp))
		canvas.draw_string(font, Vector2(left, y + 10), ("%s %d/%d" % [member.class_name, hp, int(member.max_hp)]) + (" MP:%d" % int(member.mp) if member.has("mp") else ""), HORIZONTAL_ALIGNMENT_LEFT, bar_width, ui.font("small"), ui.color("text"))
		canvas.draw_rect(Rect2(left, y + 13, bar_width, 4), ui.color("hp_background"))
		canvas.draw_rect(Rect2(left, y + 13, bar_width * ratio, 4), ui.color("hp_healthy") if ratio > 0.3 else ui.color("hp_low"))
		if state.config.has("progression"):
			var rules: Dictionary = state.config.progression
			var level := int(member.level)
			var xp_ratio := 1.0
			if level < int(rules.max_level):
				var start := Progression.threshold(level, rules)
				var end := Progression.threshold(level + 1, rules)
				xp_ratio = clampf(float(int(member.xp) - start) / float(end - start), 0.0, 1.0)
			canvas.draw_string(font, Vector2(left, y + 27), ui.text("member_level", [level]) + " " + _xp_text(member, state.config, ui), HORIZONTAL_ALIGNMENT_LEFT, bar_width, ui.font("small"), ui.color("text"))
			canvas.draw_rect(Rect2(left, y + 30, bar_width, 3), ui.color("hp_background"))
			canvas.draw_rect(Rect2(left, y + 30, bar_width * xp_ratio, 3), ui.color("accent"))
