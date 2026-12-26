extends SceneTree
## Persistent world state larger than the legacy single-file save limit.

const Reader = preload("res://engine/content/package_reader.gd")
const Loader = preload("res://engine/content/manifest_loader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const State = preload("res://engine/adventure/adventure_state.gd")
const SaveStore = preload("res://engine/adventure/save_store.gd")
const WorldStore = preload("res://engine/adventure/world_store.gd")
const WorldProgress = preload("res://engine/adventure/world_progress.gd")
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

func _write(path: String, value: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(value)
		file.close()

func _id(i: int) -> String:
	return "world_city_%03d_%s" % [i, "district".repeat(5)]

func _run() -> void:
	folder = "user://world_progress_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder.path_join("areas"))
	var fixture: Dictionary = Reader.read_json("res://tests/fixtures/reuse.json").data
	fixture.modules.adventure.erase("maps")
	fixture.modules.adventure.map_directory = "areas"
	fixture.modules.adventure.start_map = _id(0)
	_write(folder.path_join("game.json"), JSON.stringify(fixture))
	var encounters: Array = []
	for x in range(2, 34):
		encounters.append({"x": x, "y": 1, "enemy": "sentinel"})
	for i in COUNT:
		var id := _id(i)
		var directory := folder.path_join("areas").path_join(id)
		DirAccess.make_dir_recursive_absolute(directory)
		var area := {"id": id, "name": "City %d" % i, "zone_level": 1,
			"rows": ["#".repeat(35), "#P" + "M".repeat(32) + "#", "#".repeat(35)],
			"portals": [], "healers": [], "encounters": encounters}
		_write(directory.path_join("map.json"), JSON.stringify(area))
	var loaded := Loader.load_manifest(folder.path_join("game.json"))
	check(loaded.ok, "Large progress fixture validates")
	if not loaded.ok:
		printerr(loaded.errors)
		_finish()
		return
	var roster := Roster.new()
	roster.setup(loaded.data.modules.party)
	var state := State.new()
	state.setup(loaded.data.modules.adventure, roster.snapshot())
	var marked := true
	for i in COUNT - 1:
		for x in range(2, 34):
			marked = state.mark_defeated("%s:%d:1" % [_id(i), x]) and marked
	check(marked and state.world_progress.all_keys().size() == (COUNT - 1) * 32, "All 4,064 fixed encounters marked")
	check(JSON.stringify(SaveStore.snapshot(loaded.data.id, state)).to_utf8_buffer().size() > Reader.MAX_BYTES, "Legacy monolithic snapshot exceeds 64 KiB")
	var path := folder.path_join("checkpoint.json")
	check(SaveStore.write(path, loaded.data, state), "Segmented checkpoint succeeds above old limit")
	var first := Reader.read_json(path)
	if not first.ok:
		printerr(first.errors)
		_finish()
		return
	check(int(first.data.version) == 2 and not first.data.has("defeated") and first.data.world_root.length() == 64, "Small v2 header stores only root hash")
	check(FileAccess.get_file_as_string(path).to_utf8_buffer().size() < 4096 and state.world_progress.dirty.is_empty(), "Committed progress removed from dirty memory")
	var restored := SaveStore.read(path, loaded.data)
	check(not restored.is_empty(), "Large checkpoint validates and restores")
	if restored.is_empty():
		_finish()
		return
	var live: State = restored.state
	check(live.encounter_defeated(_id(0), 2, 1) and live.encounter_defeated(_id(126), 33, 1) and not live.encounter_defeated(_id(127), 2, 1), "Distant map progress restored without false completion")
	var accessible := true
	for i in COUNT - 1:
		accessible = live.encounter_defeated(_id(i), 33, 1) and accessible
	check(accessible, "All previously explored maps remain individually addressable after cache eviction")
	check(live.world_progress.cache.size() <= WorldProgress.CACHE_LIMIT and live.world_progress.dirty.is_empty(), "Bounded progress read cache")
	var first_text := FileAccess.get_file_as_string(path)
	var first_root: String = first.data.world_root
	check(live.mark_defeated("%s:2:1" % _id(127)), "New distant progress can be added")
	live.gold = 9
	check(SaveStore.write(path, loaded.data, live), "Incremental checkpoint succeeds")
	var second: Dictionary = Reader.read_json(path).data
	check(second.world_root != first_root and live.world_progress.store.writes <= 8, "Copy-on-write touches only one leaf and ancestors")
	check(FileAccess.get_file_as_string(SaveStore.backup_path(path)) == first_text, "Backup retains previous immutable root")
	var object_path: String = path + ".world/" + second.world_root.substr(0, 2) + "/" + second.world_root + ".json"
	_write(object_path, '{"broken":')
	var mirrored := SaveStore.read(path, loaded.data)
	check(not mirrored.is_empty() and mirrored.state.gold == 9, "Mirror recovers one damaged object")
	_write(object_path + ".mirror", '{"broken":')
	var recovered := SaveStore.read(path, loaded.data)
	check(not recovered.is_empty() and recovered.get("recovered", false) and recovered.state.gold == 7 and not recovered.state.encounter_defeated(_id(127), 2, 1), "Damaged new generation falls back to previous verified root")
	if not recovered.is_empty():
		recovered.state.gold = 11
		check(SaveStore.write(path, loaded.data, recovered.state), "Recovered world can be saved again")
		check(FileAccess.get_file_as_string(SaveStore.backup_path(path)) == first_text, "Damaged generation never replaces the good backup")
		check(not FileAccess.file_exists(object_path) and not FileAccess.file_exists(object_path + ".mirror"), "Unreachable damaged root and mirror reclaimed after recovery")
	# Hash integrity alone does not authorize invalid map or encounter IDs.
	var storage := WorldStore.new(path)
	var bad := storage.update("", {"unknown_city": ["2:1"]})
	var forged: Dictionary = first.data.duplicate(true)
	forged.world_root = bad.root
	check(bad.ok and SaveStore.restore(forged, loaded.data, null, path).is_empty(), "Reject unknown map in a structurally valid object")
	bad = storage.update("", {_id(0): ["1:1"]})
	forged.world_root = bad.root
	check(bad.ok and SaveStore.restore(forged, loaded.data, null, path).is_empty(), "Reject invalid encounter in a valid map")
	forged.world_root = "../outside"
	check(SaveStore.restore(forged, loaded.data, null, path).is_empty(), "Reject unsafe root reference")
	forged.world_root = "0".repeat(64)
	check(SaveStore.restore(forged, loaded.data, null, path).is_empty(), "Reject absent checkpoint object")
	# Import the previous real save format, then migrate on successful write.
	var old := State.new()
	old.setup(loaded.data.modules.adventure, roster.snapshot())
	old.mark_defeated("%s:2:1" % _id(0))
	var legacy := folder.path_join("legacy.json")
	var legacy_text := JSON.stringify(SaveStore.snapshot(loaded.data.id, old))
	_write(legacy, legacy_text)
	var migrated := SaveStore.read(legacy, loaded.data)
	check(not migrated.is_empty() and migrated.state.encounter_defeated(_id(0), 2, 1), "Version 1 remains readable")
	check(SaveStore.write(legacy, loaded.data, migrated.state) and int(Reader.read_json(legacy).data.version) == 2 and FileAccess.get_file_as_string(SaveStore.backup_path(legacy)) == legacy_text, "Next save migrates and preserves original backup")
	# A failed checkpoint never clears pending state or replaces the primary.
	var staged: State = migrated.state
	staged.mark_defeated("%s:3:1" % _id(0))
	var prior_root := staged.world_progress.root
	var prior_header := FileAccess.get_file_as_string(legacy)
	DirAccess.make_dir_absolute(legacy + ".tmp")
	check(not SaveStore.write(legacy, loaded.data, staged) and staged.world_progress.root == prior_root and not staged.world_progress.dirty.is_empty() and FileAccess.get_file_as_string(legacy) == prior_header, "Failed final header write preserves dirty progress and primary")
	DirAccess.remove_absolute(legacy + ".tmp")
	_finish()

func _remove_tree(path: String) -> void:
	for basename in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(basename))
	for basename in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(basename))
	DirAccess.remove_absolute(path)

func _finish() -> void:
	_remove_tree(folder)
	print("%d segmented world progress checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
