extends RefCounted

const Validator = preload("res://engine/content/schema_validator.gd")
const GridWorld = preload("res://engine/world/grid_world.gd")
const PartyRoster = preload("res://engine/party/party_roster.gd")
const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const AdventureState = preload("res://engine/adventure/adventure_state.gd")
const SCHEMA_PATH := "res://schemas/game.schema.json"
const MAX_BYTES := 65536

## Returns {"ok": bool, "data": Dictionary, "errors": Array[String]}.
## The caller selects a trusted package manifest path; manifests cannot load arbitrary files.
static func load_manifest(path: String) -> Dictionary:
	var schema_result := _read_json(SCHEMA_PATH)
	if not schema_result.ok:
		return schema_result
	var result := _read_json(path)
	if not result.ok:
		return result
	if not schema_result.data is Dictionary:
		return _failure("Invalid bundled schema")
	var errors := Validator.validate(result.data, schema_result.data)
	if not errors.is_empty():
		return {"ok": false, "data": {}, "errors": errors}
	var data: Dictionary = result.data
	# JSON Schema defaults are annotations; normalize after successful validation.
	if not data.has("modules"):
		data["modules"] = schema_result.data.properties.modules.default.duplicate(true)
	if data.modules.has("world"):
		var world_errors := GridWorld.validate_rows(data.modules.world.rows)
		if not world_errors.is_empty():
			return {"ok": false, "data": {}, "errors": world_errors}
	if data.modules.has("party"):
		var party_errors := PartyRoster.validate_config(data.modules.party)
		if not party_errors.is_empty():
			return {"ok": false, "data": {}, "errors": party_errors}
	if data.modules.has("adventure"):
		if not data.modules.has("party"):
			return _failure("Adventure requires a party module")
		var adventure_errors := AdventureState.validate_config(data.modules.adventure, data.modules.party)
		if data.modules.adventure.has("visuals"):
			var visual_data: Dictionary = data.modules.adventure.visuals
			adventure_errors.append_array(PixelAtlas.validate(visual_data))
			for map: Dictionary in data.modules.adventure.maps:
				if map.has("theme") and not visual_data.themes.has(map.theme):
					adventure_errors.append("Visuals: unknown theme '%s'" % map.theme)
		if not adventure_errors.is_empty():
			return {"ok": false, "data": {}, "errors": adventure_errors}
	data["schema_version"] = int(data["schema_version"])
	return {"ok": true, "data": data, "errors": []}

static func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _failure("Cannot open '%s': %s" % [path, error_string(FileAccess.get_open_error())])
	if file.get_length() > MAX_BYTES:
		return _failure("File exceeds %d bytes: %s" % [MAX_BYTES, path])
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return _failure("%s:%d: %s" % [path, parser.get_error_line(), parser.get_error_message()])
	return {"ok": true, "data": parser.data, "errors": []}

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "data": {}, "errors": [message]}
