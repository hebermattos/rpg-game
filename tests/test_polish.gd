extends SceneTree

const AudioTeardown = preload("res://tests/support/audio_teardown.gd")

const Main = preload("res://games/demo/main.tscn")
const Motion = preload("res://engine/presentation/pixel_motion.gd")
const Atlas = preload("res://engine/presentation/pixel_atlas.gd")
const Loader = preload("res://engine/content/manifest_loader.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, name: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", name)

func _run() -> void:
	var release_branch := Main.instantiate()
	release_branch._add_debug_version(false)
	check(release_branch.get_node_or_null("DebugVersion") == null, "Release branch creates no version label")
	release_branch.free()
	var main := Main.instantiate()
	root.add_child(main)
	main.title_view.start_button.pressed.emit()
	if main.language_view != null:
		main.language_view.buttons["en"].pressed.emit()
	var version_label := main.get_node_or_null("DebugVersion") as Label
	check(version_label != null, "Debug build shows the version label")
	if version_label != null:
		var version := str(ProjectSettings.get_setting("application/config/version"))
		check(not version.is_empty() and version_label.text == "v%s · DEBUG" % version, "Version comes from project settings")
		check(version_label.mouse_filter == Control.MOUSE_FILTER_IGNORE and version_label.focus_mode == Control.FOCUS_NONE, "Version label does not intercept input")
		check(version_label.anchor_right == 1.0 and version_label.anchor_bottom == 1.0 and version_label.z_index > 0, "Version label remains at bottom right above the game")
	var selection: Control = main.party_view
	check(selection != null and selection.selectors.size() == 4, "Party selection opens")
	check(selection.size == Vector2(640, 360), "Centered logical UI")
	main._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(paused, "Application pause suspends tree")
	selection._confirm()
	check(main.party_view != null, "Cannot confirm party in background")
	main._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	main._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(not paused, "Resume restores tree")
	main.game_data.modules.adventure.start_map = "village" # Preserve coverage of the district route.
	main.game_data.modules.adventure.maps[0].edge_exit = {"target_map": "outskirts", "target_x": 6, "target_y": 2}
	selection._confirm()
	var view = main.active_view
	check(view.state.members.size() == 4, "Selected party enters village")
	check(main.get_node_or_null("DebugVersion") == version_label and version_label.is_visible_in_tree(), "Debug version survives view transition")
	check(view.map_canvas.clip_contents and view.map_canvas.get_global_rect() == view.get_viewport_rect(), "Map camera covers the full exploration viewport")
	var dimensions: Vector2 = Vector2(13, 8) * view.map_canvas.tile_size
	var area: Vector2 = view.map_canvas.size
	var upper := Vector2.ZERO
	var lower := Vector2.ZERO
	for axis in 2:
		if dimensions[axis] <= area[axis]:
			upper[axis] = roundf((area[axis] - dimensions[axis]) / 2.0)
			lower[axis] = upper[axis]
		else:
			lower[axis] = roundf(area[axis] - dimensions[axis])
	check(view._camera_origin(Vector2(0, 0)) == upper, "Camera clamps or centers at upper-left")
	check(view._camera_origin(Vector2(12, 7)) == lower, "Camera clamps or centers at lower-right")
	view.map_canvas.size = Vector2(420, 258)
	check(view._camera_origin(Vector2(0, 0)) == Vector2.ZERO, "Oversized map clamps to upper-left")
	check(view._camera_origin(Vector2(12, 7)) == (Vector2(420, 258) - dimensions).round(), "Oversized map clamps to lower-right")
	view._resize_exploration()
	check(view.map_canvas.foreground.get_index() > view.map_canvas.actor_layer.get_index(), "Foreground renders above actor")
	check(not view.state.current_map().layers.ground.is_empty(), "Village has explicit ground layer")
	var visuals: Dictionary = main.game_data.modules.adventure.visuals
	var motion := Motion.new()
	motion.setup(visuals)
	for base: String in visuals.hero_sprites.values():
		var up := motion.facing_sprite(base, Vector2i.UP)
		var right := motion.facing_sprite(base, Vector2i.RIGHT)
		check(up != base and right != base and up != right, "Unique directional sprites for " + base)
		check(visuals.sprites[up] != visuals.sprites[right] and visuals.sprites[up] != visuals.sprites[base], "Directional artwork differs for " + base)
		check(motion.walk_sprite(up, 0.0) != up and motion.walk_sprite(right, 0.0) != right, "Directional walking frames for " + base)
	check(not motion.idle_pose(0.35).is_empty(), "Configured idle motion")
	view._move(Vector2i.RIGHT)
	view._process(motion.duration("walk") * 0.5)
	check(view.facing == Vector2i.RIGHT and is_equal_approx(view._walk_position().x, 4.5), "Smooth directional walk")
	view._process(motion.duration("walk") * 0.5)
	check(not view.is_processing(), "Frame updates stop after movement")
	view._start_repeat(Vector2i.RIGHT)
	check(view.held_direction == Vector2i.RIGHT and not view.repeat_timer.is_stopped(), "Hold starts repeat timer")
	view._repeat_move()
	check(view.state.player == Vector2i(6, 5), "Hold repeats one legal tile")
	view._release_repeat(Vector2i.RIGHT)
	check(view.repeat_timer.is_stopped(), "Release stops repeat")
	view._start_repeat(Vector2i.RIGHT)
	main._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(paused and view.suspended and view.held_direction == Vector2i.ZERO and view.repeat_timer.is_stopped(), "Focus loss cancels held movement")
	var cell: Vector2i = view.state.player
	view._move(Vector2i.RIGHT)
	check(view.state.player == cell, "Background input ignored")
	main._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	main._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(paused and view.suspended, "Focus regain alone does not resume backgrounded app")
	main._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(not paused and not view.suspended, "Resume after both conditions clear")
	view.state.maps["outskirts"].random_encounters.chance_percent = 100
	view.state.maps["outskirts"].random_encounters.pool = [{"enemy":"mire_slime","weight":1}]
	view._move(Vector2i.DOWN)
	view._start_repeat(Vector2i.DOWN)
	view._repeat_move()
	check(view.held_direction == Vector2i.ZERO and view.repeat_timer.is_stopped(), "Map transition cancels held movement")
	check(view.state.map_id == "outskirts" and view.fade_overlay.color.a > 0.0, "Map transition fades in")
	for direction: Vector2i in [Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.DOWN, Vector2i.DOWN]:
		view._move(direction)
	check(view.state.battle != null and not view.map_canvas.visible, "Random battle opens and hides map")
	var battle = view.state.battle
	var gold_before_battle := int(view.state.gold)
	var reward_base := int(battle.enemy.reward_gold)
	var reward_variance := int(battle.enemy.get("reward_gold_variance", 0))
	view._combat("attack")
	var elapsed: float = view.battle_animation.elapsed
	main._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	view._process(1.0)
	view._combat("attack")
	check(view.battle_animation.elapsed == elapsed and battle.turn == 1, "Paused battle freezes animation and rejects commands")
	main._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	view._process(0.25)
	var feedback: Dictionary = view.battle_animation.feedback_sample()
	check(not feedback.is_empty() and feedback.delta < 0, "Damage feedback matches impact")
	await process_frame
	view._process(3.0)
	var turns := 0
	while view.state.battle != null and turns < 20:
		view._combat("attack")
		view._process(3.0)
		turns += 1
	var reward := int(view.state.gold) - gold_before_battle
	check(view.state.battle == null and reward >= maxi(0, reward_base - reward_variance) and reward <= mini(99999, reward_base + reward_variance) and view.map_canvas.visible, "Victory returns to exploration with reward")
	check(view.state.members[0].hp < view.state.members[0].max_hp, "Damage persists")
	view.state.current_map().random_encounters.chance_percent = 0
	for direction: Vector2i in [Vector2i.UP, Vector2i.UP, Vector2i.LEFT, Vector2i.LEFT, Vector2i.LEFT, Vector2i.UP, Vector2i.UP,
		Vector2i.LEFT, Vector2i.LEFT, Vector2i.LEFT, Vector2i.UP, Vector2i.UP, Vector2i.UP, Vector2i.UP, Vector2i.UP, Vector2i.UP]:
		view._move(direction)
	view.overlay_buttons.action.pressed.emit()
	check(not view.state.healer.is_empty(), "Clinic remains reachable after combat")
	var gold_before_healing := int(view.state.gold)
	var treatment_cost := int(view.state.healer.cost)
	view._heal(0)
	check(view.state.gold == gold_before_healing - treatment_cost and view.state.members[0].hp == view.state.members[0].max_hp, "Paid healer restores injured party member")
	view._close_healer()
	check(view.map_canvas.visible and view.controls.visible, "Clinic exit restores exploration")
	var loaded := Loader.load_manifest("res://games/demo/game.json")
	var data: Dictionary = loaded.data.modules
	var bad: Dictionary = data.adventure.visuals.duplicate(true)
	bad.effects.attacks.unknown_class = "fx_warrior"
	check(not Atlas.validate_bindings(bad, data.party, data.adventure.enemies).is_empty(), "Unknown effect class binding rejected")
	bad = data.adventure.visuals.duplicate(true)
	bad.animation.directional_sprites.warrior.up = "missing"
	check(not Atlas.validate(bad).is_empty(), "Invalid directional sprite rejected")
	main.queue_free()
	await AudioTeardown.drain(self)
	print("%d polish integration checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
