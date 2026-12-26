extends RefCounted
## Conservative, bounded mark-and-sweep maintenance for an immutable world store.
## The caller protects every committed generation and the active session root.
## No deletion starts until all roots have been traversed and the header guard
## confirms that the slot did not change. Runs synchronously with save writes.

const WorldStore = preload("res://engine/adventure/world_store.gd")
const MARK_DIRECTORY := ".gc_marks"
const DELETE_BUDGET := 128
const MAX_DELETE_BUDGET := 1024
const SUFFIXES := [".json", ".json.mirror", ".json.tmp", ".json.mirror.tmp"]
const TEMP_SUFFIXES := [".json.tmp", ".json.mirror.tmp"]

var store: WorldStore
var marks_path: String
var bucket_pattern := RegEx.create_from_string("^[0-9a-f]{2}$(?![\\s\\S])")

func _init(storage: WorldStore) -> void:
	store = storage
	marks_path = store.directory.path_join(MARK_DIRECTORY)

func _result(ok: bool, removed: int = 0, limited: bool = false, reason: String = "") -> Dictionary:
	return {"ok": ok, "removed": removed, "limited": limited, "reason": reason}

func collect(roots: Array, unchanged: Callable, budget: int = DELETE_BUDGET) -> Dictionary:
	if not unchanged.is_valid() or budget <= 0 or budget > MAX_DELETE_BUDGET:
		return _result(false, 0, false, "invalid maintenance arguments")
	var parent := DirAccess.open(store.directory.get_base_dir())
	if parent == null or parent.is_link(store.directory.get_file()):
		return _result(false, 0, false, "unsafe world directory")
	if not parent.dir_exists(store.directory.get_file()):
		# No object directory is normal for a fresh or legacy save, but not
		# for a published nonempty world root.
		for root: Variant in roots:
			if root != "":
				return _result(false, 0, false, "missing world directory")
		return _result(not parent.file_exists(store.directory.get_file()))
	# Remove only old, recognizably generated scratch markers. If interrupted
	# before the sweep, the next pass starts from a completely fresh mark set.
	if not _clear_marks() or DirAccess.make_dir_absolute(marks_path) != OK:
		return _result(false, 0, false, "cannot initialize mark directory")
	var leaf := func(_id: String, _records: Array) -> bool: return true
	for root: Variant in roots:
		if not root is String or not store.verify(root, leaf, _mark):
			_clear_marks()
			return _result(false, 0, false, "unverified world root")
	var selected := _candidates(budget)
	if not selected.ok or not bool(unchanged.call()):
		_clear_marks()
		return _result(false, 0, false, "unsafe scan or changed save headers")
	var removed := 0
	var success := true
	var previous_prefix := ""
	for entry: Dictionary in selected.files:
		# Recheck the guard immediately before each bucket's deletion and
		# never follow links or remove directories, even with matching names.
		if entry.prefix != previous_prefix:
			if not bool(unchanged.call()):
				success = false
				break
			previous_prefix = entry.prefix
		if not _delete_candidate(entry):
			success = false
			break
		removed += 1
	var cleared := _clear_marks()
	return _result(success and cleared, removed, selected.files.size() == budget,
		"" if success and cleared else "maintenance incomplete")

func _bucket_name(name: String) -> bool:
	return bucket_pattern.search(name) != null

func _hash_name(hash: String, bucket: String) -> bool:
	return hash.length() == 64 and store.valid_root(hash) and hash.begins_with(bucket)

func _open(path: String) -> DirAccess:
	var access := DirAccess.open(path)
	if access != null:
		access.include_hidden = true
		access.include_navigational = false
	return access

func _mark(hash: String) -> bool:
	var prefix := hash.substr(0, 2)
	if not _hash_name(hash, prefix):
		return false
	var root := _open(marks_path)
	if root == null or root.is_link(prefix) or root.file_exists(prefix):
		return false
	var bucket_path := marks_path.path_join(prefix)
	if not root.dir_exists(prefix) and DirAccess.make_dir_absolute(bucket_path) != OK:
		return false
	var bucket := _open(bucket_path)
	var name := hash + ".mark"
	if bucket == null or bucket.is_link(name) or bucket.dir_exists(name):
		return false
	if bucket.file_exists(name):
		return true
	var file := FileAccess.open(bucket_path.path_join(name), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string("1")
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	return ok

## Null means a marker path is unsafe or unreadable; never treat it as unmarked.
func _marked(hash: String) -> Variant:
	var root := _open(marks_path)
	var prefix := hash.substr(0, 2)
	if root == null or root.is_link(prefix) or root.file_exists(prefix):
		return null
	if not root.dir_exists(prefix):
		return false
	var bucket := _open(marks_path.path_join(prefix))
	var name := hash + ".mark"
	if bucket == null or bucket.is_link(name) or bucket.dir_exists(name):
		return null
	return bucket.file_exists(name)

func _candidates(budget: int) -> Dictionary:
	var files: Array[Dictionary] = []
	var world := _open(store.directory)
	if world == null or world.list_dir_begin() != OK:
		return {"ok": false}
	var prefix := world.get_next()
	while not prefix.is_empty() and files.size() < budget:
		if _bucket_name(prefix) and world.current_is_dir() and not world.is_link(prefix):
			var bucket := _open(store.directory.path_join(prefix))
			if bucket == null or bucket.list_dir_begin() != OK:
				world.list_dir_end()
				return {"ok": false}
			var name := bucket.get_next()
			while not name.is_empty() and files.size() < budget:
				if not bucket.current_is_dir() and not bucket.is_link(name) and name.length() > 64:
					var hash := name.substr(0, 64)
					var suffix := name.substr(64)
					if _hash_name(hash, prefix) and suffix in SUFFIXES:
						var marked: Variant = _marked(hash)
						if marked == null:
							bucket.list_dir_end()
							world.list_dir_end()
							return {"ok": false}
						# An unfinished object temp file is never published.
						if not marked or suffix in TEMP_SUFFIXES:
							files.append({"prefix": prefix, "name": name, "hash": hash, "suffix": suffix})
				name = bucket.get_next()
			bucket.list_dir_end()
		prefix = world.get_next()
	world.list_dir_end()
	return {"ok": true, "files": files}

func _delete_candidate(entry: Dictionary) -> bool:
	var parent := _open(store.directory.get_base_dir())
	if parent == null or parent.is_link(store.directory.get_file()):
		return false
	var world := _open(store.directory)
	if world == null or world.is_link(entry.prefix):
		return false
	var bucket_path := store.directory.path_join(entry.prefix)
	var bucket := _open(bucket_path)
	if bucket == null or bucket.is_link(entry.name) or bucket.dir_exists(entry.name):
		return false
	var marked: Variant = _marked(entry.hash)
	if marked == null or (marked and entry.suffix not in TEMP_SUFFIXES):
		return false
	return DirAccess.remove_absolute(bucket_path.path_join(entry.name)) == OK

## Clean only the private scratch namespace. Unknown paths fail closed.
## Streaming directory iteration avoids a world-sized in-memory mark index.
func _clear_marks() -> bool:
	var world := _open(store.directory)
	if world == null or world.is_link(MARK_DIRECTORY) or world.file_exists(MARK_DIRECTORY):
		return false
	if not world.dir_exists(MARK_DIRECTORY):
		return true
	var root := _open(marks_path)
	if root == null or root.list_dir_begin() != OK:
		return false
	var prefix := root.get_next()
	while not prefix.is_empty():
		if not _bucket_name(prefix) or not root.current_is_dir() or root.is_link(prefix):
			root.list_dir_end()
			return false
		var bucket_path := marks_path.path_join(prefix)
		var bucket := _open(bucket_path)
		if bucket == null or bucket.list_dir_begin() != OK:
			root.list_dir_end()
			return false
		var name := bucket.get_next()
		while not name.is_empty():
			if bucket.current_is_dir() or bucket.is_link(name) or not name.ends_with(".mark") or not _hash_name(name.trim_suffix(".mark"), prefix):
				bucket.list_dir_end()
				root.list_dir_end()
				return false
			if DirAccess.remove_absolute(bucket_path.path_join(name)) != OK:
				bucket.list_dir_end()
				root.list_dir_end()
				return false
			name = bucket.get_next()
		bucket.list_dir_end()
		if DirAccess.remove_absolute(bucket_path) != OK:
			root.list_dir_end()
			return false
		prefix = root.get_next()
	root.list_dir_end()
	return DirAccess.remove_absolute(marks_path) == OK
