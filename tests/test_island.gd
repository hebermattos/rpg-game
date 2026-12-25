extends SceneTree

const Main = preload("res://games/demo/main.tscn")
const State = preload("res://engine/adventure/adventure_state.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const SaveStore = preload("res://engine/adventure/save_store.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)

func _run() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	main.title_view.start_button.pressed.emit()
	main._party_confirmed(main.party_view.roster.snapshot())
	var view = main.active_view
	var state: State = view.state
	var config: Dictionary = main.game_data.modules.adventure
	check(state.map_id == "island" and state.player == Vector2i(18, 14), "New game starts at the island crossroads")
	var island := state.current_map()
	check(island.rows.size() == 28 and island.rows[0].length() == 38, "Island uses the expanded bounded map")
	check(State.tile_in(island.rows, Vector2i(7, 7)) == "m" and State.tile_in(island.rows, Vector2i(10, 17)) == "t", "Mountains northwest and forest south")
	check(State.tile_in(island.rows, Vector2i(20, 6)) == "p" and State.tile_in(island.rows, Vector2i(22, 7)) == "x", "Northeastern plain contains fortified city")
	check(State.tile_in(island.rows, Vector2i(24, 5)) in ["a", "d"] and State.tile_in(island.rows, Vector2i(27, 12)) == "c", "City roofs and open gate")
	var connected := _reachable(island, state.player)
	var walkable_count := 0
	for y in island.rows.size():
		for x in island.rows[y].length():
			if State.is_walkable(island, island.rows[y][x]):
				walkable_count += 1
	check(connected.size() == walkable_count and connected.has(Vector2i(27, 8)), "All traversable island tiles connect to the starting point")
	check(not State.is_walkable(island, "w") and not State.is_walkable(island, "m") and not State.is_walkable(island, "t") and not State.is_walkable(island, "x") and not State.is_walkable(island, "a"), "Water, mountains, dense trees, city walls and roofs are impassable")
	var atlas = view.atlas
	var all_textures := true
	for definition: Dictionary in island.terrain.values():
		for id: String in definition.sprites:
			all_textures = all_textures and atlas.texture(id) != null
	check(all_textures, "Every island terrain sprite is available")
	state.player = Vector2i(10, 2)
	check(not state.move(Vector2i.UP) and state.player == Vector2i(10, 2), "Ocean collision does not move the player")
	state.player = Vector2i(11, 8)
	check(not state.move(Vector2i.LEFT), "Mountain peak blocks movement")
	state.player = Vector2i(12, 17)
	check(not state.move(Vector2i.LEFT), "Dense forest blocks movement")
	state.player = Vector2i(21, 7)
	check(not state.move(Vector2i.RIGHT), "Fortification blocks movement")
	state.player = Vector2i(18, 14)
	# Guaranteed encounter frequency proves that roads and city streets are safe.
	state.current_map().random_encounters.chance_percent = 100
	state.random_encounters.safe_steps_remaining = 0
	check(_walk(state, Vector2i.RIGHT, 9) and _walk(state, Vector2i.UP, 6) and state.map_id == "village" and state.battle == null, "Safe road and city gate lead to the market district")
	check(state.player == Vector2i(4, 5), "City entrance uses the existing district spawn")
	check(state.move(Vector2i.LEFT) and _walk(state, Vector2i.UP, 2) and state.map_id == "clinic", "City clinic remains reachable")
	check(_walk(state, Vector2i.UP, 3) and not state.healer.is_empty(), "Doctor still opens treatment")
	state.members[0].hp -= 1
	check(state.heal(0), "Doctor still restores health")
	state.close_healer()
	check(_walk(state, Vector2i.DOWN, 3) and state.map_id == "village", "Clinic exits to city")
	check(_walk(state, Vector2i.RIGHT, 4) and state.move(Vector2i.UP) and state.map_id == "equipment_shop", "City equipment shop remains reachable")
	check(_walk(state, Vector2i.UP, 3) and not state.shop.is_empty(), "Merchant still opens stock")
	state.close_shop()
	check(_walk(state, Vector2i.DOWN, 3) and state.map_id == "village", "Shop exits to city")
	check(_walk(state, Vector2i.RIGHT, 2) and _walk(state, Vector2i.UP, 2) and state.move(Vector2i.LEFT) and state.map_id == "island" and state.player == Vector2i(27, 9), "City gate returns to the island")
	var snapshot := SaveStore.snapshot(main.game_data.id, state)
	var restored := SaveStore.restore(snapshot, main.game_data)
	check(not restored.is_empty() and restored.state.player == Vector2i(27, 9), "Save restores custom walkable terrain")
	snapshot.position = [0, 0]
	check(SaveStore.restore(snapshot, main.game_data).is_empty(), "Save rejects water positions")
	# A prior district save is still accepted because its original traversable cells remain unchanged.
	snapshot.map_id = "village"
	snapshot.position = [4, 5]
	snapshot.safe_steps = 0
	check(not SaveStore.restore(snapshot, main.game_data).is_empty(), "Existing city district save remains compatible")
	state.player = Vector2i(18, 14)
	state.random_encounters.safe_steps_remaining = 0
	check(state.move(Vector2i.DOWN) and state.battle != null, "Forest trail triggers configured encounters")
	state.battle = null
	var invalid := config.duplicate(true)
	invalid.maps[-1].terrain.erase("w")
	check(not State.validate_config(invalid, main.game_data.modules.party).is_empty(), "Undeclared terrain is rejected")
	invalid = config.duplicate(true)
	invalid.maps[-1].terrain.w.encounters = true
	check(not State.validate_config(invalid, main.game_data.modules.party).is_empty(), "Blocked encounter terrain is rejected")
	invalid = config.duplicate(true)
	invalid.maps[0].portals[-1].target_x = 0
	invalid.maps[0].portals[-1].target_y = 0
	check(not State.validate_config(invalid, main.game_data.modules.party).is_empty(), "Portal cannot land on water")
	main.queue_free()
	await process_frame
	print("%d island exploration checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _walk(state: State, direction: Vector2i, count: int) -> bool:
	for i in count:
		if not state.move(direction):
			return false
	return true

func _reachable(map: Dictionary, spawn: Vector2i) -> Dictionary:
	var seen := {spawn: true}
	var queue: Array[Vector2i] = [spawn]
	var cursor := 0
	while cursor < queue.size():
		var at := queue[cursor]
		cursor += 1
		for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := at + direction
			if not seen.has(next) and State.is_walkable(map, State.tile_in(map.rows, next)):
				seen[next] = true
				queue.append(next)
	return seen
