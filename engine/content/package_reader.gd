extends RefCounted
## Expands explicit JSON references relative to a trusted package manifest.
## References cannot escape the package or recursively load unbounded content.

const StrictJson = preload("res://engine/content/strict_json.gd")
const MAX_BYTES := 65536
const MAX_TOTAL_BYTES := 524288
const MAX_FILES := 64
const MAX_DEPTH := 64
const REFERENCE_PATTERN := "^[a-z][a-z0-9_-]*(/[a-z][a-z0-9_-]*)*[.]json$"

var root: String
var total_bytes := 0
var seen: Dictionary = {}
var errors: Array[String] = []
var path_pattern := RegEx.new()
var reference_key := "$file"

func read(path: String, key: String = "$file") -> Dictionary:
	reference_key = key
	root = path.get_base_dir()
	total_bytes = 0
	seen.clear()
	errors.clear()
	path_pattern.compile(REFERENCE_PATTERN)
	var result: Variant = _load(path, 0)
	if not errors.is_empty():
		return {"ok": false, "data": {}, "errors": errors}
	return {"ok": true, "data": result, "errors": []}

## Also used to load trusted, bundled schemas without following references.
static func read_json(path: String, preserve_source: bool = false) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "data": {}, "errors": ["Cannot open '%s': %s" % [path, error_string(FileAccess.get_open_error())]]}
	var bytes := file.get_length()
	if bytes > MAX_BYTES:
		return {"ok": false, "data": {}, "errors": ["File exceeds %d bytes: %s" % [MAX_BYTES, path]]}
	var raw := file.get_buffer(bytes)
	if raw.size() != bytes:
		return {"ok": false, "data": {}, "errors": ["Incomplete JSON read: %s" % path]}
	var source := raw.get_string_from_utf8()
	if source.to_utf8_buffer() != raw:
		return {"ok": false, "data": {}, "errors": ["Invalid UTF-8: %s" % path]}
	var strict_error := StrictJson.new().check(source)
	if not strict_error.is_empty():
		return {"ok": false, "data": {}, "errors": ["%s: %s" % [path, strict_error]]}
	var parser := JSON.new()
	if parser.parse(source) != OK:
		return {"ok": false, "data": {}, "errors": ["%s:%d: %s" % [path, parser.get_error_line(), parser.get_error_message()]]}
	var result := {"ok": true, "data": parser.data, "errors": [], "bytes": bytes}
	if preserve_source:
		result["source"] = source
	return result

func _load(path: String, depth: int) -> Variant:
	if seen.has(path):
		errors.append("Repeated or circular content reference: %s" % path)
		return null
	if seen.size() >= MAX_FILES:
		errors.append("Package exceeds %d JSON files" % MAX_FILES)
		return null
	seen[path] = true
	var result := read_json(path)
	if not result.ok:
		errors.append_array(result.errors)
		return null
	total_bytes += int(result.bytes)
	if total_bytes > MAX_TOTAL_BYTES:
		errors.append("Package exceeds %d bytes" % MAX_TOTAL_BYTES)
		return null
	return _expand(result.data, depth, path)

func _expand(value: Variant, depth: int, origin: String) -> Variant:
	if not errors.is_empty():
		return null
	if depth > MAX_DEPTH:
		errors.append("Package exceeds nesting depth %d: %s" % [MAX_DEPTH, origin])
		return null
	if value is Dictionary:
		if value.has(reference_key):
			var reference: Variant = value[reference_key]
			if value.size() != 1 or not reference is String or reference.length() > 160 or path_pattern.search(reference) == null or "\n" in reference or "\r" in reference:
				errors.append("Invalid content reference in %s" % origin)
				return null
			# Reject symlinks when operating on an unpacked resource directory.
			var directory := root
			for component: String in reference.split("/"):
				var access := DirAccess.open(directory)
				if access != null and access.is_link(component):
					errors.append("Symlink content reference is not allowed: %s" % reference)
					return null
				directory = directory.path_join(component)
			return _load(root.path_join(reference), depth + 1)
		var node: Dictionary = {}
		for key: Variant in value:
			node[key] = _expand(value[key], depth + 1, origin)
			if not errors.is_empty():
				return null
		return node
	if value is Array:
		var node: Array = []
		for item: Variant in value:
			node.append(_expand(item, depth + 1, origin))
			if not errors.is_empty():
				return null
		return node
	return value
