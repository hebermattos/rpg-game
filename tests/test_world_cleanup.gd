extends SceneTree
## Mark-and-sweep must never delete either generation's reachable objects.

const Loader = preload("res://engine/content/manifest_loader.gd")
const Reader = preload("res://engine/content/package_reader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const State = preload("res://engine/adventure/adventure_state.gd")
const SaveStore = preload("res://engine/adventure/save_store.gd")
const WorldStore = preload("res://engine/adventure/world_store.gd")
const WorldCleanup = preload("res://engine/adventure/world_cleanup.gd")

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

func _path(storage: WorldStore, hash: String) -> String:
	return storage.directory.path_join(hash.substr(0, 2)).path_join(hash + ".json")

func _orphan(storage: WorldStore, label: String) -> String:
	var hash := label.sha256_text()
	var path := _path(storage, hash)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	_write(path, "interrupted object")
	return path

func _hashes(storage: WorldStore, root: String) -> Dictionary:
	var hashes := {}
	var leaf := func(_id: String, _records: Array) -> bool: return true
	var visit := func(hash: String) -> bool:
		hashes[hash] = true
		return true
	check(storage.verify(root, leaf, visit), "Reachable tree validates")
	return hashes

func _pair_exists(storage: WorldStore, hash: String) -> bool:
	var path := _path(storage, hash)
	return FileAccess.file_exists(path) and FileAccess.file_exists(path + ".mirror")

func _run() -> void:
	folder = "user://world_cleanup_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var fixture: Dictionary = Reader.read_json("res://tests/fixtures/reuse.json").data
	fixture.modules.adventure.maps.clear()
	for id: String in ["station", "sector"]:
		fixture.modules.adventure.maps.append({
			"id": id, "name": id, "rows": ["#######", "#PMMM.#", "#######"],
			"portals": [], "healers": [],
			"encounters": [{"x": 2, "y": 1, "enemy": "sentinel"}, {"x": 3, "y": 1, "enemy": "sentinel"}, {"x": 4, "y": 1, "enemy": "sentinel"}]
		})
	var entry := folder.path_join("game.json")
	_write(entry, JSON.stringify(fixture))
	var loaded := Loader.load_manifest(entry)
	check(loaded.ok, "Fixture validates")
	if not loaded.ok:
		_finish()
		return
	var game: Dictionary = loaded.data
	var roster := Roster.new()
	roster.setup(game.modules.party)
	var state := State.new()
	state.setup(game.modules.adventure, roster.snapshot())
	var slot := folder.path_join("save.json")
	var store := WorldStore.new(slot)
	state.mark_defeated("station:2:1")
	state.mark_defeated("sector:2:1")
	check(SaveStore.write(slot, game, state), "First checkpoint")
	var first_root: String = state.world_progress.root
	var first := _hashes(store, first_root)
	state.mark_defeated("station:3:1")
	check(SaveStore.write(slot, game, state), "Second checkpoint")
	var second_root: String = state.world_progress.root
	var second := _hashes(store, second_root)
	check(_pair_exists(store, first_root), "Previous generation remains available")
	var backup_text := FileAccess.get_file_as_string(slot)
	state.mark_defeated("station:4:1")
	check(SaveStore.write(slot, game, state), "Third checkpoint")
	var third_root: String = state.world_progress.root
	var third := _hashes(store, third_root)
	var obsolete := 0
	var shared := 0
	var preserved := true
	var reclaimed := true
	for hash: String in first:
		if not second.has(hash) and not third.has(hash):
			obsolete += 1
			reclaimed = reclaimed and not FileAccess.file_exists(_path(store, hash)) and not FileAccess.file_exists(_path(store, hash) + ".mirror")
		elif second.has(hash) and third.has(hash):
			shared += 1
			preserved = preserved and _pair_exists(store, hash)
	for hash: String in second.keys() + third.keys():
		preserved = preserved and _pair_exists(store, hash)
	check(obsolete > 0 and reclaimed, "Automatic sweep removes obsolete objects and mirrors")
	check(shared > 0 and preserved, "Shared and generation-specific objects survive")
	check(FileAccess.get_file_as_string(SaveStore.backup_path(slot)) == backup_text, "Backup header byte-for-byte unchanged by maintenance")
	var primary_text := FileAccess.get_file_as_string(slot)
	check(not SaveStore.read(slot, game).is_empty(), "Primary restores after cleanup")
	_write(slot, '{"broken":')
	var recovered := SaveStore.read(slot, game)
	check(not recovered.is_empty() and recovered.get("recovered", false) and recovered.state.encounter_defeated("station", 3, 1) and not recovered.state.encounter_defeated("station", 4, 1), "Backup restores correct older progress after cleanup")
	_write(slot, primary_text)

	# An active root outside the two headers is protected when explicitly supplied.
	var detached := store.update("", {"sector": ["4:1"]})
	check(detached.ok, "Create detached validated map object")
	var active := State.new()
	active.setup(game.modules.adventure, roster.snapshot())
	active.world_progress.attach(store, detached.root)
	var result := SaveStore.collect_garbage(slot, game.id, active)
	check(result.ok and _pair_exists(store, detached.root), "Explicit active root protected")
	result = SaveStore.collect_garbage(slot, game.id, state)
	check(result.ok and not _pair_exists(store, detached.root), "Detached root reclaimed when no longer protected")

	# Recognized interrupted temp objects are removable, including temps of live hashes.
	var live_path := _path(store, third_root)
	_write(live_path + ".tmp", "interrupted")
	_write(live_path + ".mirror.tmp", "interrupted")
	var foreign := live_path.get_base_dir().path_join("notes.txt")
	_write(foreign, "do not delete")
	_write(live_path + ".extra", "not an engine object")
	var wrong_bucket := live_path.get_base_dir().path_join(("other".sha256_text().substr(0, 2) + "0".repeat(62)) + ".json")
	if wrong_bucket.get_file().begins_with(third_root.substr(0, 2)):
		wrong_bucket = live_path.get_base_dir().path_join(("ff" if not third_root.begins_with("ff") else "00") + "0".repeat(62) + ".json")
	_write(wrong_bucket, "misplaced")
	var link_name := live_path.get_base_dir().path_join((third_root.substr(0, 2) + "1".repeat(62)) + ".json")
	var bucket_access := DirAccess.open(live_path.get_base_dir())
	var link_ok := bucket_access.create_link(ProjectSettings.globalize_path(foreign), ProjectSettings.globalize_path(link_name)) == OK
	result = SaveStore.collect_garbage(slot, game.id, state)
	check(result.ok and not FileAccess.file_exists(live_path + ".tmp") and not FileAccess.file_exists(live_path + ".mirror.tmp") and _pair_exists(store, third_root), "Interrupted temporary copies removed without removing live pair")
	check(FileAccess.get_file_as_string(foreign) == "do not delete" and FileAccess.file_exists(live_path + ".extra") and FileAccess.file_exists(wrong_bucket), "Unknown files and misplaced names preserved")
	check(not link_ok or (bucket_access.is_link(link_name.get_file()) and FileAccess.get_file_as_string(foreign) == "do not delete"), "Symbolic link never followed or deleted")
	if link_ok:
		DirAccess.remove_absolute(link_name)

	var garbage: Array[String] = []
	for i in 5:
		garbage.append(_orphan(store, "orphan_%d" % i))
	result = SaveStore.collect_garbage(slot, game.id, state, 2)
	var remaining := 0
	for path: String in garbage:
		remaining += int(FileAccess.file_exists(path))
	check(result.ok and result.limited and result.removed == 2 and remaining == 3, "Sweep respects physical-file deletion budget")
	result = SaveStore.collect_garbage(slot, game.id, state)
	check(result.ok and result.removed == 3, "Subsequent pass finishes previous bounded cleanup")

	# An interrupted mark pass leaves only private scratch files. They must not
	# falsely protect orphans or authorize a sweep.
	var stale := _orphan(store, "stale_marker")
	var hash := stale.get_file().trim_suffix(".json")
	var marks := store.directory.path_join(WorldCleanup.MARK_DIRECTORY).path_join(hash.substr(0, 2))
	DirAccess.make_dir_recursive_absolute(marks)
	_write(marks.path_join(hash + ".mark"), "1")
	result = SaveStore.collect_garbage(slot, game.id, state)
	check(result.ok and not FileAccess.file_exists(stale) and not DirAccess.dir_exists_absolute(store.directory.path_join(WorldCleanup.MARK_DIRECTORY)), "Interrupted mark pass safely restarted")

	var orphan := _orphan(store, "unsafe_header")
	# The scratch namespace must not be used when it contains unrelated data.
	var scratch := store.directory.path_join(WorldCleanup.MARK_DIRECTORY)
	DirAccess.make_dir_absolute(scratch)
	var stranger := scratch.path_join("notes.txt")
	_write(stranger, "preserve")
	result = SaveStore.collect_garbage(slot, game.id, state)
	check(not result.ok and result.removed == 0 and FileAccess.file_exists(orphan) and FileAccess.get_file_as_string(stranger) == "preserve", "Foreign scratch data prevents sweeping")
	DirAccess.remove_absolute(stranger)
	DirAccess.remove_absolute(scratch)
	_write(SaveStore.backup_path(slot), '{"broken":')
	result = SaveStore.collect_garbage(slot, game.id, state)
	check(not result.ok and result.removed == 0 and FileAccess.file_exists(orphan), "Malformed backup prevents any object deletion")
	var bad_backup: Dictionary = JSON.parse_string(backup_text)
	bad_backup.world_root = "0".repeat(64)
	_write(SaveStore.backup_path(slot), JSON.stringify(bad_backup))
	result = SaveStore.collect_garbage(slot, game.id, state)
	check(not result.ok and result.removed == 0 and FileAccess.file_exists(orphan) and _pair_exists(store, third_root), "Unverified root prevents any object deletion")
	_write(SaveStore.backup_path(slot), backup_text)
	DirAccess.remove_absolute(slot)
	result = SaveStore.collect_garbage(slot, game.id, state)
	check(not result.ok and result.removed == 0 and FileAccess.file_exists(orphan), "Missing primary defers cleanup")
	_write(slot, primary_text)
	result = WorldCleanup.new(store).collect([third_root, second_root], func() -> bool: return false)
	check(not result.ok and result.removed == 0 and FileAccess.file_exists(orphan), "Header guard failure defers sweep")
	# Prove the automatic hook runs only after a successful header publication.
	DirAccess.make_dir_absolute(slot + ".tmp")
	state.gold = 10
	check(not SaveStore.write(slot, game, state) and FileAccess.file_exists(orphan), "Failed save never collects objects")
	DirAccess.remove_absolute(slot + ".tmp")
	check(SaveStore.write(slot, game, state) and not FileAccess.file_exists(orphan), "Next successful save collects previously abandoned object")
	check(not SaveStore.read(slot, game).is_empty() and _pair_exists(store, third_root), "Latest progress remains readable after all passes")
	_finish()

func _remove_tree(path: String) -> void:
	for basename in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(basename))
	for basename in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(basename))
	DirAccess.remove_absolute(path)

func _finish() -> void:
	_remove_tree(folder)
	print("%d world cleanup checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
