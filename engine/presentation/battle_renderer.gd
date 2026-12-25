extends Control
## Battle-only drawing; receives a read-only presentation snapshot from the coordinator.

const PixelDrawing = preload("res://engine/presentation/pixel_drawing.gd")
const AdventureState = preload("res://engine/adventure/adventure_state.gd")
const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const PixelMotion = preload("res://engine/presentation/pixel_motion.gd")
const BattleAnimation = preload("res://engine/presentation/battle_animation.gd")
const UiSettings = preload("res://engine/presentation/ui_settings.gd")

var state: AdventureState
var atlas: PixelAtlas
var motion: PixelMotion
var battle_animation: BattleAnimation
var ui: UiSettings
var presentation_battle: RefCounted
var idle_clock := 0.0
var arena: Control
var arena_key := ""
var arena_rebuilds := 0

func setup(model: AdventureState, textures: PixelAtlas, animation: PixelMotion, timeline: BattleAnimation, settings: UiSettings) -> void:
	state = model
	atlas = textures
	motion = animation
	battle_animation = timeline
	ui = settings
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(640, 360)
	var region := ui.rect("battle_area")
	scale = region.size / Vector2(408, 151)
	position = region.position - Vector2(16, 35) * scale
	arena = Control.new()
	arena.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.show_behind_parent = true
	add_child(arena)
	arena.draw.connect(_draw_arena)
	hide()

func update_frame(playing: RefCounted, clock: float) -> void:
	presentation_battle = playing
	idle_clock = clock
	visible = playing != null or state.battle != null
	if visible:
		var key := state.map_id
		if key != arena_key:
			arena_key = key
			arena_rebuilds += 1
			arena.queue_redraw()
		queue_redraw()

func _display_hp(index: int) -> int:
	return battle_animation.hp[index] if presentation_battle != null else int(state.members[index].hp)

func _draw() -> void:
	var battle = presentation_battle if presentation_battle != null else state.battle
	if battle == null:
		return
	if not atlas.textures.is_empty():
		_draw_battle_art()
	else:
		_draw_fallback(battle)

func _draw_fallback(battle: RefCounted) -> void:
	if battle.enemies.size() > 1:
		for i in battle.enemies.size():
			var rect := _enemy_rect(i, battle.enemies.size())
			if battle.enemy_health[i] > 0:
				draw_circle(rect.get_center(), rect.size.x * 0.38, ui.color("accent"))
				_draw_enemy_bar(rect, battle, i, battle.enemy_health[i])
		return
	if battle != null:
		draw_set_transform(Vector2(218, 124))
		match battle.enemy.get("appearance", "slime"):
			"wolf":
				var fur := Color("#9b8c78")
				draw_colored_polygon(PackedVector2Array([Vector2(-60, 26), Vector2(-47, -28), Vector2(-4, -35), Vector2(17, -58), Vector2(29, -31), Vector2(50, -47), Vector2(50, -8), Vector2(67, 7), Vector2(34, 34)]), fur)
				draw_circle(Vector2(34, -15), 5, ui.color("accent"))
				draw_rect(Rect2(Vector2(-42, 19), Vector2(15, 26)), fur)
				draw_rect(Rect2(Vector2(18, 23), Vector2(15, 22)), fur)
			"beetle":
				var shell := Color("#8a9ba7")
				for i in 3:
					var y := -20 + i * 21
					draw_line(Vector2(-20, y), Vector2(-63, y + 12), shell, 7)
					draw_line(Vector2(20, y), Vector2(63, y + 12), shell, 7)
				draw_circle(Vector2.ZERO, 43, shell)
				draw_circle(Vector2(0, -35), 22, Color("#54646f"))
				draw_line(Vector2.ZERO + Vector2(0, -20), Vector2(0, 38), ui.color("background"), 3)
			_:
				draw_circle(Vector2.ZERO, 53, Color("#68b97c"))
				draw_rect(Rect2(Vector2(-43, 5), Vector2(86, 35)), Color("#68b97c"))
				draw_circle(Vector2(-18, -9), 6, ui.color("background"))
				draw_circle(Vector2(18, -9), 6, ui.color("background"))
		draw_set_transform(Vector2.ZERO)
		draw_rect(Rect2(Vector2(154, 178), Vector2(128, 8)), Color("#354b4e"))
		draw_rect(Rect2(Vector2(154, 178), Vector2(128.0 * battle.enemy_hp / int(battle.enemy.hp), 8)), ui.color("accent"))

func _draw_arena() -> void:
	if not state.has_active_map():
		return
	var theme := atlas.theme_for(state.current_map())
	if theme.is_empty() and atlas.textures.is_empty():
		return
	if not theme.is_empty():
		var floor_texture := atlas.texture(theme.battle_floor)
		for y in 4:
			for x in 9:
				PixelDrawing.sprite(arena, floor_texture, Rect2(16 + x * 46, 46 + y * 34, 46, 34))
		for i in 9:
			PixelDrawing.sprite(arena, atlas.texture(theme.wall), Rect2(16 + i * 46, 35, 46, 38))
	arena.draw_rect(Rect2(16, 35, 408, 151), Color("#10252b33"), false, 2)

func _draw_battle_art() -> void:
	var battle = presentation_battle if presentation_battle != null else state.battle
	var centers: Dictionary = {}
	for i in state.members.size():
		var member := state.members[i]
		var column := 0 if member.row == "back" else 1
		var position_in_row := 0
		for j in i:
			if state.members[j].row == member.row:
				position_in_row += 1
		var count_in_row := 0
		for ally: Dictionary in state.members:
			if ally.row == member.row:
				count_in_row += 1
		var size := minf(52.0, 110.0 / maxf(1.0, count_in_row))
		var pos := Vector2(30 + column * 65, 76 + position_in_row * size)
		centers[i] = pos + Vector2.ONE * size * 0.5
		if presentation_battle == null and i == battle.turn:
			draw_rect(Rect2(pos, Vector2.ONE * size), ui.color("active_turn"), false, 2)
		var pose: Dictionary = motion.idle_pose(idle_clock, i * 0.15)
		if presentation_battle != null and battle_animation.actor_is_animating(i):
			pose = battle_animation.actor_pose(i).duplicate()
			if pose.get("alpha", 100) == 0:
				pose["alpha"] = 100
		elif _display_hp(i) == 0:
			pose = {"scale_y": 25, "tint": "#777777"}
		PixelDrawing.pose(self, atlas.hero(member.class_id), Rect2(pos, Vector2.ONE * size), pose)
		if presentation_battle == null and _display_hp(i) > 0:
			_draw_modifiers(battle, i, Rect2(pos, Vector2.ONE * size))
	for i in battle.enemies.size():
		var rect := _enemy_rect(i, battle.enemies.size())
		var actor: int = -1 - i
		centers[actor] = rect.get_center()
		var pose: Dictionary = motion.idle_pose(idle_clock, 0.3 + i * 0.1)
		var health: int = battle.enemy_health[i]
		if presentation_battle != null:
			health = battle_animation.enemy_health[i]
			if battle_animation.actor_is_animating(actor):
				pose = battle_animation.actor_pose(actor)
		if health > 0 or (presentation_battle != null and battle_animation.actor_is_animating(actor)):
			PixelDrawing.pose(self, atlas.enemy(battle.enemies[i].get("appearance", "slime")), rect, pose, -1)
		if health > 0:
			_draw_enemy_bar(rect, battle, i, health)
	if presentation_battle != null:
		_draw_combat_effect(centers)
		_draw_feedback(centers)

func _enemy_rect(index: int, count: int) -> Rect2:
	if count == 1:
		return Rect2(246, 58, 124, 124)
	# Stable slots avoid movement when an enemy is defeated.
	var columns := mini(3, count)
	var rows := ceili(float(count) / columns)
	var cell := Vector2(64, 140.0 / rows)
	var side := minf(60.0, cell.y - 11.0)
	return Rect2(Vector2(222, 42) + Vector2(index % columns, floori(float(index) / columns)) * cell, Vector2.ONE * side)

func _draw_enemy_bar(rect: Rect2, battle: RefCounted, index: int, health: int) -> void:
	if battle.enemies.size() > 1:
		if presentation_battle == null and index == battle.selected_enemy:
			draw_rect(rect, ui.color("active_turn"), false, 2)
		draw_string(ui.typeface(), rect.position + Vector2(2, 11), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ui.color("text"))
	var bar := Rect2(rect.position.x, rect.end.y, rect.size.x, 4)
	draw_rect(bar, ui.color("hp_background"))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(float(health) / int(battle.enemies[index].hp), 0.0, 1.0), bar.size.y)), ui.color("accent"))
	if presentation_battle == null:
		_draw_modifiers(battle, -1 - index, rect)

func _draw_modifiers(battle: RefCounted, actor: int, rect: Rect2) -> void:
	var summary: String = battle.modifiers.summary(actor, ui.catalog)
	if summary.is_empty():
		return
	var at := rect.position + Vector2(0, 9)
	var font := ui.typeface()
	draw_string_outline(font, at, summary, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 9, 3, ui.color("feedback_outline"))
	draw_string(font, at, summary, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 9, ui.color("text"))


func _draw_combat_effect(centers: Dictionary) -> void:
	var sample := battle_animation.effect_sample()
	if sample.is_empty():
		return
	var source: Vector2 = centers.get(sample.source, Vector2.ZERO)
	var target: Vector2 = centers.get(sample.target, Vector2.ZERO)
	var center := target
	var size := float(sample.size)
	if sample.stage == "launch":
		if sample.mode == "projectile":
			center = source.lerp(target, sample.progress)
			size *= 0.70
		else:
			center = source
	else:
		size *= lerpf(0.75, 1.0, sample.progress)
	var destination := Rect2((center - Vector2.ONE * size * 0.5).round(), Vector2.ONE * roundf(size))
	PixelDrawing.pose(self, atlas.texture(sample.frame), destination, {}, 1, target.x < source.x and sample.mode == "projectile")


func _draw_feedback(centers: Dictionary) -> void:
	var sample := battle_animation.feedback_sample()
	if sample.is_empty() or sample.delta == 0:
		return
	var center: Vector2 = centers[sample.actor]
	var label := "+%d" % sample.delta if sample.delta > 0 else str(-sample.delta)
	var color := ui.color("feedback_heal") if sample.delta > 0 else ui.color("feedback_damage")
	var font := ui.typeface()
	var at := Vector2(center.x - font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.font("feedback")).x * 0.5, maxf(52.0, center.y - 24.0 - 20.0 * sample.progress))
	draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.font("feedback"), 5, ui.color("feedback_outline"))
	draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.font("feedback"), color)
