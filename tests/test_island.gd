extends SceneTree

const AudioTeardown = preload("res://tests/support/audio_teardown.gd")

const Main = preload("res://games/demo/main.tscn")
const State = preload("res://engine/adventure/adventure_state.gd")
const Roaming = preload("res://engine/adventure/roaming_npcs.gd")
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
	if main.language_view != null:
		main.language_view.buttons["en"].pressed.emit()
	main._party_confirmed(main.party_view.roster.snapshot())
	var view = main.active_view
	var state: State = view.state
	var config: Dictionary = main.game_data.modules.adventure
	check(state.map_id == "starter_village" and state.player == Vector2i(7, 5), "New game starts inside Fernbrook Village")
	check(state.zone_level() == 1 and not state.current_map().has("random_encounters"), "Starter village is level one and encounter-free")
	_check_villagers(view, state)
	_check_random_wandering(state.current_map())
	var starter_save := SaveStore.restore(SaveStore.snapshot(main.game_data.id, state), main.game_data)
	check(not starter_save.is_empty() and starter_save.state.map_id == "starter_village", "Save restores starter village")
	check(state.current_map().healers.is_empty(), "No healer stands outdoors")
	check(_walk(state, Vector2i.LEFT, 4) and _walk(state, Vector2i.UP, 2) and state.map_id == "starter_clinic", "Left cottage door enters the village clinic")
	check(state.zone_level() == 1 and not state.current_map().has("random_encounters"), "Clinic remains safe and level one")
	var clinic_save := SaveStore.restore(SaveStore.snapshot(main.game_data.id, state), main.game_data)
	check(not clinic_save.is_empty() and clinic_save.state.map_id == "starter_clinic", "Save restores the house interior")
	check(_walk(state, Vector2i.UP, 2) and state.interact(Vector2i.UP) and not state.healer.is_empty(), "Starter village healer is inside the house")
	state.members[0].hp -= 1
	check(state.heal(0), "Starter village healer restores health")
	state.close_healer()
	check(_walk(state, Vector2i.DOWN, 3) and state.map_id == "starter_village" and state.player == Vector2i(3, 4), "Clinic exit returns to the front of the cottage")
	check(state.move(Vector2i.DOWN) and _walk(state, Vector2i.RIGHT, 4) and _walk(state, Vector2i.DOWN, 4) and state.map_id == "island" and state.player == Vector2i(18, 16), "South exit leads to forest on island")
	check(state.zone_level() == 1, "Village entrance is in the level-one forest")
	check(state.move(Vector2i.LEFT) and state.map_id == "starter_village" and state.player == Vector2i(7, 5), "Village icon enters the starter settlement")
	check(_walk(state, Vector2i.DOWN, 4) and state.map_id == "island", "Village exit works after re-entry")
	for route: Array in [[Vector2i.UP, 5], [Vector2i.LEFT, 7], [Vector2i.RIGHT, 7], [Vector2i.DOWN, 4]]:
		state._enter_map({"target_map": "starter_village", "target_x": 7, "target_y": 5})
		check(_walk(state, route[0], route[1]) and state.map_id == "island", "Village edge returns to island")
	for route: Array in [[Vector2i.LEFT, 4], [Vector2i.RIGHT, 8], [Vector2i.DOWN, 2]]:
		state._enter_map({"target_map": "village", "target_x": 4, "target_y": 5})
		check(_walk(state, route[0], route[1]) and state.map_id == "island", "City edge returns to island")
	state._enter_map({"target_map": "island", "target_x": 18, "target_y": 16})
	var island := state.current_map()
	check(island.rows.size() == 28 and island.rows[0].length() == 38, "Island uses the expanded bounded map")
	check(State.tile_in(island.rows, Vector2i(7, 7)) == "m" and State.tile_in(island.rows, Vector2i(10, 17)) == "t", "Mountains northwest and forest south")
	check(State.tile_in(island.rows, Vector2i(20, 6)) == "p" and State.tile_in(island.rows, Vector2i(27, 8)) == "D", "Northeastern plain contains a single city portal")
	check(State.tile_in(island.rows, Vector2i(17, 16)) == "D" and island.portals.size() == 2, "Island has village and city icons")
	check(State.tile_in(island.rows, Vector2i(24, 5)) == "p" and State.tile_in(island.rows, Vector2i(27, 12)) == "r", "Former city footprint is traversable plains and road")
	check(island.portals[0].sprite == "city_icon" and island.portals[1].sprite == "town_icon" and island.portals[0].sprite != island.portals[1].sprite, "Distinct settlement sprites are configured")
	var connected := _reachable(island, state.player)
	var walkable_count := 0
	for y in island.rows.size():
		for x in island.rows[y].length():
			if State.is_walkable(island, island.rows[y][x]):
				walkable_count += 1
	check(connected.size() == walkable_count and connected.has(Vector2i(27, 8)) and connected.has(Vector2i(17, 16)), "All traversable island tiles connect to the starting point")
	check(not State.is_walkable(island, "w") and not State.is_walkable(island, "m") and not State.is_walkable(island, "t"), "Water, mountains and dense trees are impassable")
	var atlas = view.atlas
	var all_textures := true
	for definition: Dictionary in island.terrain.values():
		for id: String in definition.sprites:
			all_textures = all_textures and atlas.texture(id) != null
	check(all_textures, "Every island terrain sprite is available")
	check(atlas.texture("city_icon") != null and atlas.texture("town_icon") != null and atlas.texture("city_icon") != atlas.texture("town_icon"), "Both settlement icons have distinct cached textures")
	state.player = Vector2i(10, 2)
	check(not state.move(Vector2i.UP) and state.player == Vector2i(10, 2), "Ocean collision does not move the player")
	state.player = Vector2i(11, 8)
	check(not state.move(Vector2i.LEFT), "Mountain peak blocks movement")
	state.player = Vector2i(12, 17)
	check(not state.move(Vector2i.LEFT), "Dense forest blocks movement")
	state.player = Vector2i(18, 14)
	check(state.zone_level() == 2, "Crossroads use the plains level")
	# Use the same enemy template and guaranteed rolls to verify actual battle scaling.
	var template: Dictionary = state.enemies["mire_slime"].duplicate(true)
	state.current_map().random_encounters.chance_percent = 100
	state.current_map().random_encounters.pool = [{"enemy": "mire_slime", "weight": 1}]
	for route: Array in [
		[Vector2i(18, 14), Vector2i.DOWN, 1, "forest trail"],
		[Vector2i(18, 14), Vector2i.RIGHT, 2, "city road"],
		[Vector2i(18, 14), Vector2i.LEFT, 2, "plains"],
		[Vector2i(16, 13), Vector2i.UP, 3, "mountain road"],
		[Vector2i(12, 12), Vector2i.LEFT, 3, "mountain foothills"],
		[Vector2i(10, 3), Vector2i.UP, 3, "mountain coast"],
		[Vector2i(17, 25), Vector2i.DOWN, 1, "forest coast"],
		[Vector2i(18, 3), Vector2i.UP, 2, "plains coast"]
	]:
		state.player = route[0]
		state.random_encounters.safe_steps_remaining = 0
		check(state.move(route[1]) and state.battle != null and state.zone_level() == route[2], "Encounter level on %s" % route[3])
		if state.battle != null:
			var enemy: Dictionary = state.battle.enemy
			check(enemy.level == route[2] and enemy.hp == roundi(template.hp * (1.0 + (route[2] - 1) * 0.2)) and enemy.reward_xp == roundi(template.reward_xp * (1.0 + (route[2] - 1) * 0.25)), "Enemy stats and XP scale on %s" % route[3])
		state.battle = null
	check(state.enemies["mire_slime"] == template, "Regional encounters do not mutate enemy templates")
	state.player = Vector2i(18, 14)
	state.current_map().random_encounters.chance_percent = 0
	check(_walk(state, Vector2i.RIGHT, 9) and state.move(Vector2i.UP), "Road connects to the city outskirts")
	state.current_map().random_encounters.chance_percent = 100
	state.random_encounters.safe_steps_remaining = 0
	check(state.move(Vector2i.UP) and state.battle != null and state.battle.enemy.level == 2, "Former city footprint is still dangerous outdoors")
	state.battle = null
	state.current_map().random_encounters.chance_percent = 0
	check(_walk(state, Vector2i.UP, 3), "Reach adjacent to city icon")
	state.current_map().random_encounters.chance_percent = 100
	state.random_encounters.safe_steps_remaining = 0
	check(state.move(Vector2i.UP) and state.map_id == "village" and state.battle == null, "City icon enters the safe district without an encounter")
	check(state.zone_level() == 2, "City district is level two")
	check(state.player == Vector2i(4, 5), "City entrance uses the existing district spawn")
	check(state.move(Vector2i.LEFT) and _walk(state, Vector2i.UP, 2) and state.map_id == "clinic", "City clinic remains reachable")
	check(_walk(state, Vector2i.UP, 2) and state.interact(Vector2i.UP) and not state.healer.is_empty(), "Doctor still opens treatment")
	state.members[0].hp -= 1
	check(state.heal(0), "Doctor still restores health")
	state.close_healer()
	check(_walk(state, Vector2i.DOWN, 3) and state.map_id == "village", "Clinic exits to city")
	check(_walk(state, Vector2i.RIGHT, 4) and state.move(Vector2i.UP) and state.map_id == "equipment_shop", "City equipment shop remains reachable")
	check(_walk(state, Vector2i.UP, 2) and state.interact(Vector2i.UP) and not state.shop.is_empty() and state.shop_pending, "Merchant opens greeting before stock")
	check(state.answer_shop(true) and not state.shop_pending and not state.shop.stock.is_empty(), "Merchant opens stock after consent")
	state.close_shop()
	check(_walk(state, Vector2i.DOWN, 3) and state.map_id == "village", "Shop exits to city")
	check(_walk(state, Vector2i.RIGHT, 5) and state.map_id == "island" and state.player == Vector2i(27, 9), "City edge returns to the island")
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
	view._refresh()
	check(view.header.text.contains("2"), "Exploration header displays current zone level")
	state.player = Vector2i(18, 15)
	view._refresh()
	check(view.header.text.contains("1"), "Exploration header updates on regional change")
	var invalid := config.duplicate(true)
	invalid.maps.filter(func(area: Dictionary) -> bool: return area.id == "island")[0].terrain.erase("w")
	check(not State.validate_config(invalid, main.game_data.modules.party).is_empty(), "Undeclared terrain is rejected")
	invalid = config.duplicate(true)
	invalid.maps.filter(func(area: Dictionary) -> bool: return area.id == "island")[0].terrain.w.encounters = true
	check(not State.validate_config(invalid, main.game_data.modules.party).is_empty(), "Blocked encounter terrain is rejected")
	for level in [0, 1.5, 51]:
		invalid = config.duplicate(true)
		invalid.maps.filter(func(area: Dictionary) -> bool: return area.id == "island")[0].terrain.f.zone_level = level
		check(not State.validate_config(invalid, main.game_data.modules.party).is_empty(), "Invalid terrain zone level rejected")
	invalid = config.duplicate(true)
	invalid.maps.filter(func(area: Dictionary) -> bool: return area.id == "island")[0].terrain.w.zone_level = 3
	check(not State.validate_config(invalid, main.game_data.modules.party).is_empty(), "Blocked terrain zone level rejected")
	invalid = config.duplicate(true)
	invalid.maps[0].edge_exit.target_x = 0
	invalid.maps[0].edge_exit.target_y = 0
	check(not State.validate_config(invalid, main.game_data.modules.party).is_empty(), "Portal cannot land on water")
	# Check the entire campaign range without expanding the actual island.
	var range_config := config.duplicate(true)
	var maximum := int(range_config.progression.max_level)
	check(maximum == 50, "Demo character and zone maximum is fifty")
	for level in range(1, maximum + 1):
		range_config.zones[0].level = level
		range_config.maps.filter(func(area: Dictionary) -> bool: return area.id == "island")[0].terrain.f.zone_level = level
		check(State.validate_config(range_config, main.game_data.modules.party).is_empty(), "Map and terrain accept zone level %d" % level)
	range_config.zones[0].level = 51
	check(not State.validate_config(range_config, main.game_data.modules.party).is_empty(), "Map zone above character cap rejected")
	range_config.zones[0].level = 2
	range_config.start_map = "island"
	var high_state := State.new()
	var high_roster := Roster.new()
	high_roster.setup(main.game_data.modules.party)
	high_state.setup(range_config, high_roster.snapshot(), 123)
	high_state.current_map().random_encounters.chance_percent = 100
	high_state.current_map().random_encounters.pool = [{"enemy": "mire_slime", "weight": 1}]
	high_state.random_encounters.safe_steps_remaining = 0
	check(high_state.move(Vector2i.DOWN) and high_state.battle != null and high_state.battle.enemy.level == 50, "Level fifty terrain produces a level fifty enemy even for a level one party")
	if high_state.battle != null:
		check(high_state.battle.enemy.hp == roundi(template.hp * (1.0 + 49 * 0.2)) and high_state.battle.enemy.reward_xp == roundi(template.reward_xp * (1.0 + 49 * 0.25)), "Level fifty enemy uses the configured scaling")
	high_state.battle = null
	for member: Dictionary in high_state.members:
		member.level = 50
	check(high_state.move(Vector2i.UP) and high_state.zone_level() == 2 and high_state.battle != null and high_state.battle.enemy.level == 2, "High-level party does not raise a low-level zone")
	main.queue_free()
	await AudioTeardown.drain(self)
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

func _check_villagers(view: Control, state: State) -> void:
	var actors := state.active_npcs()
	check(actors.size() == 2 and not view.npc_timer.is_stopped(), "Two villagers patrol while exploration is active")
	if actors.size() != 2:
		return
	check(view.atlas.texture(actors[0].definition.sprite) != null and view.atlas.texture(actors[1].definition.sprite) != null, "Both villagers have original sprites")
	state.roaming_npcs.initialize(12345)
	var first: Vector2i = actors[0].position
	var second: Vector2i = actors[1].position
	view._tick_npcs()
	check(actors[0].position != first and actors[1].position != second, "Independent timer advances both patrols without player movement")
	first = actors[0].position
	view._open_menu()
	view._tick_npcs()
	check(actors[0].position == first and view.npc_timer.is_stopped(), "Patrols pause in the party menu")
	view._close_menu()
	# Fix positions for the interaction test, independently of random movement.
	first = Vector2i(5, 4)
	actors[0].position = first
	actors[1].position = Vector2i(9, 4)
	state.player = first + Vector2i.DOWN
	view._move(Vector2i.UP)
	check(not state.npc_dialogue_active and state.player == first + Vector2i.DOWN, "Walking into a villager only turns the party")
	view.overlay_buttons.action.pressed.emit()
	check(state.player == first + Vector2i.DOWN and state.npc_dialogue_active and view.status.text.begins_with("Mira:"), "Action opens the villager dialogue without entering its tile")
	check(not view.controls.visible and view.map_canvas.visible and not view.status.visible and view.panel.dialogue != null, "Villager dialogue opens a bubble over the map")
	var bubble: PanelContainer = view.panel.dialogue
	var style := bubble.get_theme_stylebox("panel") as StyleBoxFlat
	check(style.bg_color == Color.BLACK and bubble.content.get_child(0).get_theme_color("font_color") == Color.WHITE, "Dialogue uses black background and white text")
	check(bubble.position + bubble.size * 0.5 == Vector2(320, 180), "Dialogue is centered")
	check(not state.move(Vector2i.DOWN) and not state.can_manage_equipment() and view.npc_timer.is_stopped(), "Dialogue pauses movement, menu and patrols")
	check(bubble.content.get_child_count() == 1, "Informational dialogue contains only its message")
	var key := InputEventKey.new()
	key.keycode = KEY_X
	key.pressed = true
	key.echo = true
	view._unhandled_key_input(key)
	check(state.npc_dialogue_active, "Repeated key does not dismiss a newly opened message")
	key.echo = false
	view._unhandled_key_input(key)
	check(not state.npc_dialogue_active and view.controls.visible and view.panel == null and state.player == first + Vector2i.DOWN, "Any fresh key closes informational dialogue without movement")
	state.player = Vector2i(6, 4)
	state.advance_npcs()
	check(actors[0].position != state.player and actors[1].position != state.player, "Wanderers avoid the party")
	state.player = Vector2i(7, 5)
	state.npc_dialogue_active = false
	state.message = state.catalog.text("explore")
	state.roaming_npcs.map_id = ""
	view._reset_walk()
	view._refresh()

func _check_random_wandering(area: Dictionary) -> void:
	var first := Roaming.new()
	var second := Roaming.new()
	first.initialize(712)
	second.initialize(712)
	var player := Vector2i(7, 5)
	first.sync(area, player)
	second.sync(area, player)
	var visited: Array[Dictionary] = [{}, {}]
	var valid := true
	var reproducible := true
	for tick in 600:
		var previous: Array[Vector2i] = []
		for actor: Dictionary in first.actors:
			previous.append(actor.position)
		first.advance(player)
		second.advance(player)
		var occupied := {}
		for i in first.actors.size():
			var cell: Vector2i = first.actors[i].position
			visited[i][cell] = true
			valid = valid and Roaming.can_roam(area, cell) and cell != player and not occupied.has(cell)
			valid = valid and (absi(cell.x - previous[i].x) + absi(cell.y - previous[i].y)) <= 1
			reproducible = reproducible and cell == second.actors[i].position
			occupied[cell] = true
	check(valid, "Random wandering respects terrain, events and occupancy")
	check(reproducible, "Seeded wandering is reproducible")
	check(visited[0].size() > 15 and visited[1].size() > 15, "Both NPCs explore beyond their previous patrol routes")
	var arrival := Roaming.new()
	arrival.initialize(12)
	var spawn := Vector2i(5, 4)
	arrival.sync(area, spawn)
	check(arrival.actors.size() == 2 and arrival.at(spawn).is_empty(), "Loading on an NPC spawn relocates it safely")
	var corridor := {"id": "test", "rows": ["#####", "#P..#", "#####"], "npcs": [{"id": "walker", "spawn": [2, 1]}]}
	var blocked := Roaming.new()
	blocked.initialize(12)
	blocked.sync(corridor, Vector2i(3, 1))
	check(not blocked.advance(Vector2i(3, 1)) and blocked.actors[0].position == Vector2i(2, 1), "A trapped wanderer waits")
	check(blocked.advance(Vector2i(1, 1)) and blocked.actors[0].position == Vector2i(3, 1), "Wandering resumes when a tile becomes free")
	var legacy := Roaming.new()
	corridor.npcs = [{"id": "patrol", "route": [[2, 1], [3, 1]]}]
	legacy.sync(corridor, Vector2i(1, 1))
	check(legacy.advance(Vector2i(1, 1)) and legacy.actors[0].position == Vector2i(3, 1) and legacy.advance(Vector2i(1, 1)) and legacy.actors[0].position == Vector2i(2, 1), "Legacy patrol definitions still work")
	# Exercise the configured maximum NPC count on a crowded map.
	var crowded := {"id": "crowded", "rows": ["#######", "#P....#", "#.....#", "#.....#", "#.....#", "#######"], "npcs": []}
	for i in 16:
		var cell_index := i + 1
		crowded.npcs.append({"id": "npc_%d" % i, "spawn": [1 + cell_index % 5, 1 + int(cell_index / 5.0)]})
	var busy := Roaming.new()
	busy.initialize(451)
	busy.sync(crowded, Vector2i(1, 1))
	var collision_free := busy.actors.size() == 16
	var moved := false
	for tick in 300:
		moved = busy.advance(Vector2i(1, 1)) or moved
		var occupied := {}
		for actor: Dictionary in busy.actors:
			var cell: Vector2i = actor.position
			collision_free = collision_free and not occupied.has(cell) and Roaming.can_roam(crowded, cell)
			occupied[cell] = true
	check(collision_free and moved, "Sixteen NPCs can wander in a crowded map without overlapping")
