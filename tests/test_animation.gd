extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Motion = preload("res://engine/presentation/pixel_motion.gd")
const Timeline = preload("res://engine/presentation/battle_animation.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const View = preload("res://engine/adventure/adventure_view.gd")

var count := 0
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	count += 1
	if not condition:
		failed = true
		printerr(description)

func _run() -> void:
	var loaded := Loader.load_manifest("res://games/demo/game.json")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	var config: Dictionary = loaded.data.modules.adventure
	var visuals: Dictionary = config.visuals
	var motion := Motion.new()
	motion.setup(visuals)
	check(is_equal_approx(motion.duration("walk"), float(visuals.animation.clips.walk.duration_ms) / 1000.0), "Configured walk duration")
	for base: String in visuals.hero_sprites.values():
		var frame: String = motion.walk_sprite(base, 0.0)
		check(frame != base and visuals.sprites[frame] != visuals.sprites[base], "Distinct step frame for " + base)
	check(motion.pose("attack", 0.5).x > 0, "Attack moves toward opponent")
	check(motion.pose("hit", 0.0).tint == "#ff7777", "Damage flash")
	check(motion.pose("defeat", 1.0).alpha == 0, "Enemy defeat fades")
	var timeline := Timeline.new()
	var events: Array[Dictionary] = [
		{"kind":"attack", "actor":0, "target":-1, "hp":2},
		{"kind":"attack", "actor":-1, "target":1, "hp":0},
	]
	var starting_hp: Array[int] = [10, 5]
	timeline.start(starting_hp, 8, events, motion)
	check(timeline.active() and timeline.enemy_hp == 8 and timeline.hp[1] == 5, "HP is preserved before impact")
	check(timeline.actor_is_animating(0), "Player attacks first")
	timeline.advance(0.25)
	check(timeline.enemy_hp == 2 and timeline.actor_is_animating(-1), "Enemy receives damage at impact")
	timeline.advance(0.20)
	check(timeline.actor_is_animating(-1) and timeline.hp[1] == 5, "Enemy counterattack follows hit")
	timeline.advance(0.24)
	check(timeline.hp[1] == 0 and timeline.actor_is_animating(1), "Party damage follows counterattack")
	timeline.advance(0.20)
	check(timeline.actor_is_animating(1) and timeline.active(), "Defeat phase remains visible")
	timeline.advance(1.0)
	check(not timeline.active() and starting_hp[1] == 5, "Timeline completes without modifying source HP")
	motion.setup({})
	timeline.start(starting_hp, 8, events, motion)
	check(not timeline.active() and timeline.enemy_hp == 2 and timeline.hp[1] == 0, "Missing configuration plays instantly")
	var disabled := visuals.duplicate(true)
	disabled.animation.enabled = false
	motion.setup(disabled)
	check(motion.duration("attack") == 0.0, "Animation can be disabled")
	var roster := Roster.new()
	roster.setup(loaded.data.modules.party)
	var view := View.new()
	root.add_child(view)
	view.setup(config, roster.snapshot())
	var initial: Vector2i = view.state.player
	view._move(Vector2i.RIGHT)
	check(view.state.player == initial + Vector2i.RIGHT and view._walk_position() == Vector2(initial), "Walk updates state immediately, sprite interpolates")
	view._process(view.motion.duration("walk") * 0.5)
	check(is_equal_approx(view._walk_position().x, initial.x + 0.5), "Walk midpoint")
	view._process(view.motion.duration("walk") * 0.5)
	check(view._walk_position() == Vector2(view.state.player) and not view.is_processing(), "Walk finishes at tile and stops redraw processing")
	view.state._start_battle("mire_slime")
	view._refresh()
	view.state.battle.enemy_hp = 1
	view._combat("attack")
	check(view.state.battle == null and view.presentation_battle != null and not view.controls.visible, "Victory holds battle view through animation")
	var cell: Vector2i = view.state.player
	view._move(Vector2i.RIGHT)
	check(view.state.player == cell, "Movement locked during terminal animation")
	view._process(3.0)
	check(view.presentation_battle == null and view.controls.visible, "Victory restores exploration")
	# A nine-enemy formation exposes all targets and independent sprite slots.
	var group: Array[String] = []
	for i in 9:
		group.append("glow_mite")
	view.state._start_group(group)
	view._refresh()
	var selector: OptionButton
	for child in view.panel.get_children():
		if child is OptionButton:
			selector = child
	check(selector != null and selector.item_count == 9, "All nine targets are selectable")
	if selector != null:
		selector.item_selected.emit(8)
	check(view.state.battle.selected_enemy == 8, "Target selector changes the battle target")
	var slots_valid := true
	for i in 9:
		var rect: Rect2 = view.battle_renderer._enemy_rect(i, 9)
		slots_valid = slots_valid and Rect2(16, 35, 408, 151).encloses(rect)
		for j in i:
			slots_valid = slots_valid and not rect.intersects(view.battle_renderer._enemy_rect(j, 9))
	check(slots_valid, "Nine enemy sprites fit without overlap")
	view._combat("attack")
	check(view.presentation_battle != null and view.state.battle != null, "Partial victory preserves combat during animation")
	view._process(3.0)
	check(view.presentation_battle == null and view.state.battle != null, "Partial victory returns to battle controls")
	view.state.battle = null
	# Verify defeat likewise retains the battlefield and later shows restart.
	for i in view.state.members.size():
		view.state.members[i].hp = 1 if i == 0 else 0
	view.state._start_battle("mire_slime")
	view._refresh()
	view._combat("defend")
	check(view.state.game_over and view.presentation_battle != null, "Defeat retains animated battlefield")
	view._process(3.0)
	check(view.presentation_battle == null and view.state.game_over and not view.controls.visible, "Defeat returns to restart panel")
	print("%d animation checks passed" % count if not failed else "Animation checks failed")
	quit(1 if failed else 0)
