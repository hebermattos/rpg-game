extends RefCounted

const GameLocalization = preload("res://engine/content/game_localization.gd")
const PackageReader = preload("res://engine/content/package_reader.gd")
const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const Validator = preload("res://engine/content/schema_validator.gd")
const GridWorld = preload("res://engine/world/grid_world.gd")
const PartyRoster = preload("res://engine/party/party_roster.gd")
const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const AdventureValidator = preload("res://engine/adventure/adventure_validator.gd")
const MapRepository = preload("res://engine/content/map_repository.gd")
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
	else:
		var localization_errors := GameLocalization.validate(data)
		if not localization_errors.is_empty():
			return {"ok": false, "data": {}, "errors": localization_errors}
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
		var adventure: Dictionary = data.modules.adventure
		var adventure_errors: Array[String] = []
		if not adventure.has("maps") and not adventure.has("map_directory"):
			return _failure("Adventure requires inline maps or a map directory")
		if adventure.has("visuals"):
			var visual_data: Dictionary = data.modules.adventure.visuals
			var catalog_errors := PixelAtlas.normalize_catalog(visual_data)
			if not catalog_errors.is_empty():
				return {"ok": false, "data": {}, "errors": catalog_errors}
			adventure_errors.append_array(PixelAtlas.validate(visual_data))
			adventure_errors.append_array(PixelAtlas.validate_bindings(visual_data, data.modules.party, data.modules.adventure.enemies))
		for map: Dictionary in adventure.get("maps", []):
			adventure_errors.append_array(PixelAtlas.validate_map(map, adventure.get("visuals", {})))
		var lookup := Callable()
		var repository: MapRepository
		if adventure.has("map_directory"):
			# Only the trusted entry path selects the filesystem root. Internal
			# metadata is injected after schema validation, never read from JSON.
			adventure["_map_root"] = path.get_base_dir()
			adventure["_map_languages"] = ["en"] + data.modules.get("presentation", {}).get("locales", {}).keys()
			if adventure.has("visuals"):
				var refs := {"sprites": {}, "themes": {}}
				for sprite: String in adventure.visuals.sprites:
					refs.sprites[sprite] = true
				for theme: String in adventure.visuals.themes:
					refs.themes[theme] = true
				adventure["_map_visual_refs"] = refs
			repository = MapRepository.new()
			repository.setup(adventure)
			for map: Dictionary in adventure.get("maps", []):
				if repository.contains_external(map.id):
					adventure_errors.append("Adventure: duplicate inline and external map '%s'" % map.id)
			lookup = repository.lookup
		adventure_errors.append_array(AdventureValidator.validate_config(adventure, data.modules.party, lookup))
		if repository != null and not adventure_errors.is_empty():
			adventure_errors.append_array(repository.errors)
		if not adventure_errors.is_empty():
			return {"ok": false, "data": {}, "errors": adventure_errors}
	data["schema_version"] = int(data["schema_version"])
	return {"ok": true, "data": data, "errors": []}

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "data": {}, "errors": [message]}
