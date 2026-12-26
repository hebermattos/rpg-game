extends RefCounted
## Immutable content-addressed radix tree: one leaf per map, bounded branch fanout.
## A save header atomically publishes a root hash after all referenced nodes exist.
## Nodes shared by the primary and backup generations are never modified in place.

const Reader = preload("res://engine/content/package_reader.gd")
const MAP_PATTERN := "^[a-z][a-z0-9_-]{0,63}$(?![\\s\\S])"
const HASH_PATTERN := "^[0-9a-f]{64}$(?![\\s\\S])"
const CELL_PATTERN := "^(0|[1-9][0-9]?):(0|[1-9][0-9]?)$(?![\\s\\S])"
const HEX := "0123456789abcdef"
const MAX_RECORDS := 32 # Same bound as fixed encounters in one map.

var directory: String
var map_pattern := RegEx.create_from_string(MAP_PATTERN)
var hash_pattern := RegEx.create_from_string(HASH_PATTERN)
var cell_pattern := RegEx.create_from_string(CELL_PATTERN)
var reads := 0
var writes := 0

func _init(save_path: String) -> void:
	directory = save_path + ".world"

func valid_map(id: String) -> bool:
	return map_pattern.search(id) != null

func valid_root(root: String) -> bool:
	return root.is_empty() or hash_pattern.search(root) != null

func _valid_records(records: Variant) -> bool:
	if not records is Array or records.is_empty() or records.size() > MAX_RECORDS:
		return false
	var seen := {}
	for key: Variant in records:
		if not key is String or cell_pattern.search(key) == null or seen.has(key):
			return false
		seen[key] = true
	return true

func _node_path(hash: String) -> String:
	if hash_pattern.search(hash) == null:
		return ""
	var parent := directory.get_base_dir()
	var parts := [directory.get_file(), hash.substr(0, 2), hash + ".json"]
	for part: String in parts:
		var access := DirAccess.open(parent)
		if access != null and access.is_link(part):
			return ""
		parent = parent.path_join(part)
	return parent

func _read_node(hash: String) -> Dictionary:
	var path := _node_path(hash)
	if path.is_empty():
		return {}
	reads += 1
	var node := _read_copy(path, hash)
	if node.is_empty():
		node = _read_copy(path + ".mirror", hash)
	return node

func _read_copy(path: String, hash: String) -> Dictionary:
	var access := DirAccess.open(path.get_base_dir())
	if access == null or access.is_link(path.get_file()):
		return {}
	var read := Reader.read_json(path, true)
	if not read.ok or read.source.sha256_text() != hash or not read.data is Dictionary:
		return {}
	var node: Dictionary = read.data
	if node.has("map") and node.size() == 2 and node.map is String and valid_map(node.map) and _valid_records(node.get("defeated")):
		return node
	if node.size() != 1 or not node.get("children") is Dictionary:
		return {}
	var children: Dictionary = node.children
	if children.is_empty() or children.size() > 16:
		return {}
	for key: String in children:
		if key.length() != 1 or key not in HEX or not children[key] is String or hash_pattern.search(children[key]) == null:
			return {}
	return node

func _write_node(node: Dictionary) -> String:
	var encoded := JSON.stringify(node)
	var hash := encoded.sha256_text()
	var path := _node_path(hash)
	if path.is_empty() or encoded.to_utf8_buffer().size() > Reader.MAX_BYTES:
		return ""
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return ""
	# Two independently written copies protect both checkpoint headers from
	# a single damaged shared object. Unchanged objects are not rewritten.
	var changed := false
	for copy: String in [path, path + ".mirror"]:
		if _read_copy(copy, hash).is_empty():
			if not _write_copy(copy, encoded):
				return ""
			changed = true
	if changed:
		writes += 1
	return hash

func _write_copy(path: String, encoded: String) -> bool:
	# The temp file is unique to this immutable object. Only a verified
	# reconstruction of the exact hash may repair a damaged object.
	var temp := path + ".tmp"
	var access := DirAccess.open(path.get_base_dir())
	if access == null or access.is_link(path.get_file()) or access.is_link(temp.get_file()):
		return false
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(encoded)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return false
	return true

## An empty root means no permanent progress. Missing/corrupt nodes are errors,
## never silently interpreted as a map without progress.
func lookup(root: String, id: String) -> Dictionary:
	if not valid_map(id) or not valid_root(root):
		return {"ok": false}
	var digest := id.sha256_text()
	var hash := root
	for depth in 65:
		if hash.is_empty():
			return {"ok": true, "records": []}
		var node := _read_node(hash)
		if node.is_empty():
			return {"ok": false}
		if node.has("map"):
			if not node.map.sha256_text().begins_with(digest.substr(0, depth)):
				return {"ok": false}
			return {"ok": true, "records": node.defeated if node.map == id else []}
		if depth == 64:
			return {"ok": false}
		hash = node.children.get(digest[depth], "")
	return {"ok": false}

## Verify one complete committed generation using depth-first traversal.
## Prefix validation prevents misplaced/repeated leaves. No global index is loaded.
func verify(root: String, visit: Callable, visit_node: Callable = Callable()) -> bool:
	return valid_root(root) and (root.is_empty() or _verify_node(root, "", visit, visit_node))

func _verify_node(hash: String, prefix: String, visit: Callable, visit_node: Callable) -> bool:
	var node := _read_node(hash)
	if node.is_empty():
		return false
	if visit_node.is_valid() and not bool(visit_node.call(hash)):
		return false
	if node.has("map"):
		return node.map.sha256_text().begins_with(prefix) and bool(visit.call(node.map, node.defeated))
	if prefix.length() >= 64:
		return false
	for digit: String in node.children:
		if not _verify_node(node.children[digit], prefix + digit, visit, visit_node):
			return false
	return true

## Copy-on-write batch update. Only branches affected by dirty maps are rebuilt.
## Writes are immutable; the caller publishes the returned root separately.
func update(root: String, changes: Dictionary) -> Dictionary:
	if not valid_root(root):
		return {"ok": false}
	for id: String in changes:
		if not valid_map(id) or not _valid_records(changes[id]):
			return {"ok": false}
	if changes.is_empty():
		return {"ok": true, "root": root}
	var result := _update_node(root, changes, 0)
	return {"ok": not result.is_empty(), "root": result}

func _update_node(root: String, changes: Dictionary, depth: int) -> String:
	var existing := {} if root.is_empty() else _read_node(root)
	if not root.is_empty() and existing.is_empty():
		return ""
	var edits := changes
	var children: Dictionary = {}
	if existing.has("map"):
		edits = changes.duplicate()
		if not edits.has(existing.map):
			edits[existing.map] = existing.defeated
	elif existing.has("children"):
		children = existing.children.duplicate()
	if children.is_empty() and edits.size() == 1:
		var id: String = edits.keys()[0]
		var records: Array = edits[id].duplicate()
		records.sort()
		return _write_node({"map": id, "defeated": records})
	if depth >= 64:
		return ""
	var groups := {}
	for id: String in edits:
		var digit: String = id.sha256_text()[depth]
		if not groups.has(digit):
			groups[digit] = {}
		groups[digit][id] = edits[id]
	for digit: String in groups:
		var updated := _update_node(children.get(digit, ""), groups[digit], depth + 1)
		if updated.is_empty():
			return ""
		children[digit] = updated
	return _write_node({"children": children})
