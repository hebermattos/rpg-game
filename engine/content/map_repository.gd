extends RefCounted
## Resolves one independently bounded map package by stable ID; no world index.
## The active area is pinned by AdventureState, not by this small LRU cache.

const Reader = preload("res://engine/content/package_reader.gd")
const Validator = preload("res://engine/content/schema_validator.gd")
const AdventureValidator = preload("res://engine/adventure/adventure_validator.gd")
const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const Localization = preload("res://engine/content/game_localization.gd")
const CACHE_LIMIT := 4
const ID_PATTERN := "^[a-z][a-z0-9_-]{0,63}$(?![\\s\\S])"

static var map_schema: Dictionary = {}
var config: Dictionary
var root := ""
var locale := "en"
var enemy_index: Dictionary = {}
var item_index: Dictionary = {}
var cache: Dictionary = {}
var order: Array[String] = []
var errors: Array[String] = []
var reads := 0
var pattern := RegEx.create_from_string(ID_PATTERN)

func setup(data: Dictionary, language: String = "en") -> void:
	config = data
	root = data.get("_map_root", "")
	locale = language
	cache.clear()
	order.clear()
	reads = 0
	enemy_index.clear()
	item_index.clear()
	for enemy: Dictionary in data.enemies:
		enemy_index[enemy.id] = enemy
	for group: Array in data.get("equipment_catalogs", []):
		for item: Dictionary in group:
			item_index[item.id] = item
	for item: Dictionary in data.get("consumables", []):
		item_index[item.id] = item

func _safe_path(id: String) -> String:
	if root.is_empty() or pattern.search(id) == null:
		return ""
	var directory: String = config.get("map_directory", "")
	if pattern.search(directory) == null:
		return ""
	var path := root
	for component: String in [directory, id, "map.json"]:
		var access := DirAccess.open(path)
		if access != null and access.is_link(component):
			return ""
		path = path.path_join(component)
	return path

func contains_external(id: String) -> bool:
	var path := _safe_path(id)
	return not path.is_empty() and FileAccess.file_exists(path)

func lookup(id: String) -> Dictionary:
	errors.clear()
	if cache.has(id):
		order.erase(id)
		order.append(id)
		return cache[id]
	var path := _safe_path(id)
	if path.is_empty():
		return {}
	if map_schema.is_empty():
		var schema := Reader.new().read("res://schemas/maps.json", "$ref")
		if not schema.ok:
			errors.assign(schema.errors)
			return {}
		map_schema = schema.data.items
	reads += 1
	var result := Reader.new().read(path)
	if not result.ok:
		errors.assign(result.errors)
		return {}
	errors.append_array(Validator.validate(result.data, map_schema))
	if not errors.is_empty():
		return {}
	var map: Dictionary = result.data
	if map.id != id:
		errors.append("Adventure: map ID does not match directory '%s'" % id)
	if not map.has("zone_level"):
		errors.append("Adventure: external map '%s' requires zone_level" % id)
	errors.append_array(AdventureValidator.validate_map(map, config, enemy_index, item_index))
	var visuals: Dictionary = config.get("_map_visual_refs", {})
	if not visuals.is_empty():
		errors.append_array(PixelAtlas.validate_map(map, visuals))
	errors.append_array(Localization.validate_map(map, config.get("_map_languages", ["en"])))
	if not errors.is_empty():
		return {}
	Localization.localize_map(map, locale)
	if order.size() >= CACHE_LIMIT:
		cache.erase(order.pop_front())
	cache[id] = map
	order.append(id)
	return map
