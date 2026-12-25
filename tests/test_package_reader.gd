extends SceneTree

const PackageReader = preload("res://engine/content/package_reader.gd")
const Loader = preload("res://engine/content/manifest_loader.gd")
var checks := 0
var failures := 0
var package_root: String
var files: Array[String] = []

func _initialize() -> void:
	package_root = "user://package_test_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(package_root.path_join("nested"))
	_write("nested/data.json", {"rows": {"$file": "rows.json"}})
	_write("rows.json", ["PTE"])
	_write("game.json", {"modules": {"world": {"$file": "nested/data.json"}}})
	var reader := PackageReader.new()
	var result := reader.read(package_root.path_join("game.json"))
	_check(result.ok and result.data.modules.world.rows == ["PTE"], "References are relative to package root, including array values")
	for value: Variant in [
		{"$file": "../outside.json"}, {"$file": "/etc/passwd"},
		{"$file": "res://secret.json"}, {"$file": "rows.json", "rows": []},
		{"$file": "game.json"}, {"$file": 12}, {"$file": "rows.json\n"},
		[{"$file": "rows.json"}, {"$file": "rows.json"}],
		{"$file": "missing.json"},
	]:
		_write("game.json", value)
		_check(not reader.read(package_root.path_join("game.json")).ok, "Reject invalid reference: %s" % str(value))
	_write("cycle.json", {"$file": "game.json"})
	_write("game.json", {"$file": "cycle.json"})
	_check(not reader.read(package_root.path_join("game.json")).ok, "Reject indirect cycle")
	_write("large.json", "x".repeat(65536))
	_write("game.json", {"$file": "large.json"})
	_check(not reader.read(package_root.path_join("game.json")).ok, "Enforce 64 KiB per file")
	_write("invalid_data.json", {"rows": ["bad"]})
	_write("game.json", {"schema_version": 1, "id": "temp", "title": "Temporary", "modules": {"world": {"$file": "invalid_data.json"}}})
	_check(not Loader.load_manifest(package_root.path_join("game.json")).ok, "Expanded data is validated against the game schema")
	var references: Array = []
	for i in 64:
		var name := "part_%d.json" % i
		_write(name, [])
		references.append({"$file": name})
	_write("game.json", references)
	_check(not reader.read(package_root.path_join("game.json")).ok, "Enforce total file limit")
	references.clear()
	for i in 9:
		var name := "part_%d.json" % i
		_write(name, "x".repeat(64000))
		references.append({"$file": name})
	_write("game.json", references)
	_check(not reader.read(package_root.path_join("game.json")).ok, "Enforce aggregate byte limit")
	var deep: Variant = "leaf"
	for i in 66:
		deep = [deep]
	_write("game.json", deep)
	_check(not reader.read(package_root.path_join("game.json")).ok, "Enforce nesting depth")
	var demo := Loader.load_manifest("res://games/demo/game.json")
	_check(demo.ok and demo.data.modules.party.classes.size() == 8, "Split demo loads all classes")
	var map_ids: Dictionary = {}
	var enemy_ids: Dictionary = {}
	if demo.ok:
		for area: Dictionary in demo.data.modules.adventure.maps:
			map_ids[area.id] = true
		for enemy: Dictionary in demo.data.modules.adventure.enemies:
			enemy_ids[enemy.id] = true
	_check(demo.ok and map_ids.has_all(["village", "clinic", "outskirts", "equipment_shop", "starter_village", "starter_clinic", "island"]) and enemy_ids.has_all(["mire_slime", "thorn_wolf", "stone_beetle"]), "Split demo loads required areas and enemies")
	_check(demo.ok and demo.data.modules.adventure.visuals.sprites.has_all(["grass", "door", "warrior", "doctor", "town_icon", "city_icon"]), "Split demo loads sprites")
	_check(demo.ok and demo.data.modules.adventure.visuals.themes.world_map.portal == "town_icon", "World map uses town sprite")
	var alternate := Loader.load_manifest("res://tests/fixtures/alternate.json")
	_check(alternate.ok, "Inline legacy manifests stay compatible")
	for file in files:
		DirAccess.remove_absolute(package_root.path_join(file))
	DirAccess.remove_absolute(package_root.path_join("nested"))
	DirAccess.remove_absolute(package_root)
	print("%d package reader checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _write(path: String, data: Variant) -> void:
	var file := FileAccess.open(package_root.path_join(path), FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	if not files.has(path):
		files.append(path)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)
