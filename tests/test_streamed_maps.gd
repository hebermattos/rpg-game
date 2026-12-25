extends SceneTree
## A world larger than both former global map and file budgets.

const Loader = preload("res://engine/content/manifest_loader.gd")
const Reader = preload("res://engine/content/package_reader.gd")
const MapRepository = preload("res://engine/content/map_repository.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const State = preload("res://engine/adventure/adventure_state.gd")
const SaveStore = preload("res://engine/adventure/save_store.gd")
const Catalog = preload("res://engine/content/text_catalog.gd")
const View = preload("res://engine/adventure/adventure_view.gd")
const Atlas = preload("res://engine/presentation/pixel_atlas.gd")
const COUNT := 128
var checks := 0
var failures := 0
var folder: String

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)

func _write(path: String, value: Variant, padding: int = 0) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(value) + " ".repeat(padding))
	f.close()

func _id(i: int) -> String:
	return "city_%03d" % i

func _run() -> void:
	folder = "user://streamed_maps_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder.path_join("areas"))
	var fixture: Dictionary = Reader.read_json("res://tests/fixtures/reuse.json").data
	var adventure: Dictionary = fixture.modules.adventure
	adventure.erase("maps")
	adventure.map_directory = "areas"
	adventure.start_map = _id(0)
	adventure.starting_gold = 40
	adventure.consumables = [{"id": "potion", "name": "Potion", "type": "consumable", "price": 2,
		"sell_price": 1, "effect": {"type": "heal", "amount": 10}}]
	_write(folder.path_join("game.json"), fixture)
	for i in COUNT:
		var id := _id(i)
		var path := folder.path_join("areas").path_join(id)
		DirAccess.make_dir_recursive_absolute(path)
		_write(path.path_join("rows.json"), ["#####", "#PDM#", "#..S#", "#####"])
		var pixels: Array = []
		for row in 16:
			pixels.append("a".repeat(16))
		_write(path.path_join("art.json"), {
			"palette": {"a": "#%02x8040" % i},
			"sprites": {"local_guide": pixels, "local_shop": pixels, "local_gate": pixels,
				"local_wall": pixels, "local_floor": pixels},
			"sprite_groups": [{id + "_unique": pixels}],
			"themes": {"local_theme": {"floor": ["local_floor"], "wall": "local_wall",
				"portal": "local_gate", "healer": "local_guide", "battle_floor": "local_floor"}}
		})
		var map := {
			"id": id, "name": id, "zone_level": 2,
			"rows": {"$file": "rows.json"},
			"art": {"$file": "art.json"}, "theme": "local_theme",
			"portals": [{"x": 2, "y": 1, "target_map": _id(i + 1), "target_x": 1, "target_y": 1, "sprite": "local_gate"}],
			"healers": [],
			"encounters": [{"x": 3, "y": 1, "enemy": "sentinel"}],
			"npcs": [{"id": "guide", "name": "Guide", "dialogue": "Hello", "spawn": [1, 2], "sprite": "local_guide"}],
			"shops": [{"x": 3, "y": 2, "name": "Shop", "kind": "consumables", "stock": ["potion"], "sprite": "local_shop"}],
			"translations": {"test": {"map.%s.name" % id: "Localized %s" % id,
				"npc.%s.guide.dialogue" % id: "Local greeting",
				"shop.%s.3.2.name" % id: "Local shop"}}
		}
		_write(path.path_join("map.json"), map, 5000)
	var loaded := Loader.load_manifest(folder.path_join("game.json"))
	check(loaded.ok, "Campaign with 384 map JSON files and over 512 KiB loads")
	if not loaded.ok:
		printerr(loaded.errors)
		_cleanup()
		quit(1)
		return
	var roster := Roster.new()
	roster.setup(loaded.data.modules.party)
	var state := State.new()
	state.setup(loaded.data.modules.adventure, roster.snapshot(), 42, Catalog.new(loaded.data.modules.presentation))
	check(state.maps.is_empty() and state.has_active_map() and state.map_repository.reads == 1, "Only the starting map loads during setup")
	check(state.current_map().name == "Localized city_000" and state.zone_level() == 2, "Per-map localization and difficulty")
	check(state.map_for("../outside").is_empty(), "Unsafe map IDs rejected")
	var atlas := Atlas.new()
	atlas.setup({})
	atlas.activate_map(state.current_map())
	check(atlas.area_textures.size() == 6 and atlas.textures.is_empty() and atlas.texture("city_000_unique") != null, "Local art loaded without shared atlas")
	var first_color := atlas.texture("local_floor").get_image().get_pixel(0, 0)
	for i in range(1, COUNT):
		check(state.move(Vector2i.RIGHT) and state.map_id == _id(i), "Travel to " + _id(i))
		atlas.activate_map(state.current_map())
		check(atlas.area_textures.size() == 6 and atlas.texture(_id(i) + "_unique") != null and atlas.texture(_id(i - 1) + "_unique") == null, "Release prior art in " + _id(i))
	check(atlas.area_builds == COUNT and first_color != atlas.texture("local_floor").get_image().get_pixel(0, 0), "768 scoped sprites across world; repeated local ID has area-specific pixels")
	atlas.activate_map(state.current_map())
	check(atlas.area_builds == COUNT, "No texture rebuild on same map")
	check(state.map_repository.cache.size() <= MapRepository.CACHE_LIMIT and state.map_repository.reads == COUNT, "Bounded cache without loading unrelated maps")
	check(state.current_map().id == _id(COUNT - 1), "Active map stays pinned")
	var previous := state.player
	var rng := state.random_encounters.rng.state
	check(not state.move(Vector2i.RIGHT) and state.player == previous and state.map_id == _id(COUNT - 1) and state.random_encounters.rng.state == rng, "Missing destination leaves travel state intact")
	check(state.interact(Vector2i.DOWN) and state.message.contains("Local greeting"), "Local NPC dialogue on distant map")
	state.dismiss_npc_dialogue()
	state.player = Vector2i(2, 2)
	check(state.interact(Vector2i.RIGHT) and state.shop.name == "Local shop" and state.answer_shop(true), "Localized shop opens on distant map")
	check(state.buy_consumable("potion") and state.equipment.inventory.potion == 1 and state.gold == 38, "Purchase uses shared inventory")
	state.close_shop()
	state.mark_defeated("city_000:3:1")
	var saved := SaveStore.snapshot(loaded.data.id, state)
	var restored := SaveStore.restore(saved, loaded.data)
	check(not restored.is_empty() and restored.state.map_id == _id(COUNT - 1) and restored.state.equipment.inventory.potion == 1 and restored.state.encounter_defeated("city_000", 3, 1), "Save restores distant map, inventory and past encounter")
	saved.defeated.append("city_999:3:1")
	check(SaveStore.restore(saved, loaded.data).is_empty(), "Save rejects unknown external encounter")
	# Actual renderer works with no inline maps; the active area remains pinned
	# even when the renderer asks for destination labels.
	var view := View.new()
	root.add_child(view)
	view.setup(loaded.data.modules.adventure, roster.snapshot(), null, null, state)
	view._redraw_map()
	await process_frame
	check(view.state.has_active_map() and view.header.text.contains("Localized"), "Streamed map renders in exploration")
	check(view.atlas.texture("local_guide") != null and view.atlas.area_textures.size() == 6, "Actual exploration view activates the local atlas")
	view.queue_free()
	await process_frame
	# An existing inline town can connect to a new external district and back.
	var inline: Dictionary = Reader.new().read(folder.path_join("areas/city_000/map.json")).data
	inline.id = "station"
	inline.erase("translations")
	adventure.maps = [inline]
	adventure.start_map = "station"
	var second_path := folder.path_join("areas/city_001/map.json")
	var second: Dictionary = Reader.new().read(second_path).data
	second.portals[0].target_map = "station"
	_write(second_path, second)
	_write(folder.path_join("game.json"), fixture)
	var hybrid := Loader.load_manifest(folder.path_join("game.json"))
	check(hybrid.ok, "Existing inline map can link to a streamed map")
	if hybrid.ok:
		var mixed := State.new()
		mixed.setup(hybrid.data.modules.adventure, roster.snapshot())
		check(mixed.move(Vector2i.RIGHT) and mixed.map_id == "city_001" and mixed.move(Vector2i.RIGHT) and mixed.map_id == "station", "Travel in both directions between map storage modes")
	inline.id = "city_000"
	adventure.start_map = "city_000"
	_write(folder.path_join("game.json"), fixture)
	check(not Loader.load_manifest(folder.path_join("game.json")).ok, "Reject inline and external ID collision")
	# An invalid map is never admitted to the cache.
	var first := folder.path_join("areas/city_000/map.json")
	var invalid: Dictionary = Reader.new().read(first).data
	invalid.id = "wrong_id"
	_write(first, invalid)
	var repository := MapRepository.new()
	repository.setup(loaded.data.modules.adventure)
	check(repository.lookup("city_000").is_empty(), "Reject mismatched directory ID")
	invalid.id = "city_000"
	invalid.zone_level = 1000
	_write(first, invalid)
	check(repository.lookup("city_000").is_empty(), "Reject invalid external map level")
	_cleanup()
	print("%d streamed map checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _cleanup() -> void:
	for i in COUNT:
		var path := folder.path_join("areas").path_join(_id(i))
		DirAccess.remove_absolute(path.path_join("rows.json"))
		DirAccess.remove_absolute(path.path_join("art.json"))
		DirAccess.remove_absolute(path.path_join("map.json"))
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder.path_join("areas"))
	DirAccess.remove_absolute(folder.path_join("game.json"))
	DirAccess.remove_absolute(folder)
