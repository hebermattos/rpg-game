extends RefCounted

const GameLocalization = preload("res://engine/content/game_localization.gd")
const PackageReader = preload("res://engine/content/package_reader.gd")
const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const Validator = preload("res://engine/content/schema_validator.gd")
const GridWorld = preload("res://engine/world/grid_world.gd")
const PartyRoster = preload("res://engine/party/party_roster.gd")
const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const AdventureState = preload("res://engine/adventure/adventure_state.gd")
const SCHEMA_PATH := "res://schemas/game.schema.json"
static var bundled_schema: Dictionary = {}

## Returns {"ok": bool, "data": Dictionary, "errors": Array[String]}.
## The caller selects a trusted package manifest path; manifests cannot load arbitrary files.
static func load_manifest(path: String) -> Dictionary:
	if bundled_schema.is_empty():
		var schema_result := PackageReader.new().read(SCHEMA_PATH, "$ref")
		if not schema_result.ok:
			return schema_result
		if not schema_result.data is Dictionary:
			return _failure("Invalid bundled schema")
		bundled_schema = schema_result.data
	var result := PackageReader.new().read(path)
	if not result.ok:
		return result
	var errors := Validator.validate(result.data, bundled_schema)
	if not errors.is_empty():
		return {"ok": false, "data": {}, "errors": errors}
	var data: Dictionary = result.data
	# JSON Schema defaults are annotations; normalize after successful validation.
	if not data.has("modules"):
		data["modules"] = bundled_schema.properties.modules.default.duplicate(true)
	if data.modules.has("presentation"):
		var presentation_errors := UiSettings.validate(data.modules.presentation)
		presentation_errors.append_array(GameLocalization.validate(data))
		var art: String = data.modules.presentation.get("title_background", "")
		if not art.is_empty() and not ResourceLoader.exists(path.get_base_dir().path_join(art), "Texture2D"):
			presentation_errors.append("Presentation: missing title background '%s'" % art)
		if not presentation_errors.is_empty():
			return {"ok": false, "data": {}, "errors": presentation_errors}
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
			var catalog_errors := PixelAtlas.normalize_catalog(visual_data)
			if not catalog_errors.is_empty():
				return {"ok": false, "data": {}, "errors": catalog_errors}
			adventure_errors.append_array(PixelAtlas.validate(visual_data))
			adventure_errors.append_array(PixelAtlas.validate_bindings(visual_data, data.modules.party, data.modules.adventure.enemies))
			for map: Dictionary in data.modules.adventure.maps:
				for portal: Dictionary in map.portals:
					if portal.has("sprite") and not visual_data.sprites.has(portal.sprite):
						adventure_errors.append("Visuals: unknown portal sprite '%s' in %s" % [portal.sprite, map.id])
				for npc: Dictionary in map.get("npcs", []):
					if npc.has("sprite") and not visual_data.sprites.has(npc.sprite):
						adventure_errors.append("Visuals: unknown NPC sprite '%s' in %s" % [npc.sprite, map.id])
				for shop: Dictionary in map.get("shops", []):
					if shop.has("sprite") and not visual_data.sprites.has(shop.sprite):
						adventure_errors.append("Visuals: unknown shop sprite '%s' in %s" % [shop.sprite, map.id])
				for symbol: String in map.get("terrain", {}):
					for sprite: String in map.terrain[symbol].get("sprites", []):
						if not visual_data.sprites.has(sprite):
							adventure_errors.append("Visuals: unknown terrain sprite '%s' in %s" % [sprite, map.id])
				for layer: String in map.get("layers", {}):
					var occupied: Dictionary = {}
					for cell: Dictionary in map.layers[layer]:
						var at := Vector2i(int(cell.x), int(cell.y))
						if at.y >= map.rows.size() or at.x >= map.rows[at.y].length() or occupied.has(at):
							adventure_errors.append("Visuals: invalid or duplicate layer cell in %s/%s" % [map.id, layer])
						occupied[at] = true
						if not visual_data.sprites.has(cell.sprite):
							adventure_errors.append("Visuals: unknown layer sprite %s" % cell.sprite)
				if map.has("theme") and not visual_data.themes.has(map.theme):
					adventure_errors.append("Visuals: unknown theme '%s'" % map.theme)
		if not adventure_errors.is_empty():
			return {"ok": false, "data": {}, "errors": adventure_errors}
	data["schema_version"] = int(data["schema_version"])
	return {"ok": true, "data": data, "errors": []}

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "data": {}, "errors": [message]}
