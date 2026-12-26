extends RefCounted
## Versioned, package-scoped local saves. Only exploration state is persisted.

const GameLocalization = preload("res://engine/content/game_localization.gd")
const TextCatalog = preload("res://engine/content/text_catalog.gd")
const Reader = preload("res://engine/content/package_reader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const State = preload("res://engine/adventure/adventure_state.gd")
const Progression = preload("res://engine/party/progression.gd")
const PartyResources = preload("res://engine/party/party_resources.gd")
const Currency = preload("res://engine/economy/currency.gd")
const WorldStore = preload("res://engine/adventure/world_store.gd")
const WorldCleanup = preload("res://engine/adventure/world_cleanup.gd")
const VERSION = 2
const LEGACY_VERSION = 1

static func path_for(game_id: String) -> String:
	return "user://save_%s.json" % game_id

static func _header(game_id: String, state: State) -> Dictionary:
	var heroes: Array = []
	for member: Dictionary in state.members:
		var hero := {}
		for key: String in ["class_id", "row", "level", "xp", "attributes", "equipment", "hp", "mp"]:
			if member.has(key):
				hero[key] = member[key]
		hero.attributes = member.attributes.duplicate()
		for attribute: String in hero.attributes:
			hero.attributes[attribute] = int(hero.attributes[attribute])
		heroes.append(hero)
	return {
		"version": VERSION, "game_id": game_id, "map_id": state.map_id, "locale": state.catalog.locale,
		"position": [state.player.x, state.player.y], "gold": state.gold,
		"members": heroes, "inventory": state.equipment.inventory,
		"safe_steps": state.random_encounters.safe_steps_remaining,
		"encounter_rng": str(state.random_encounters.rng.state),
		"reward_rng": str(state.reward_rng.state)
	}.duplicate(true)

## Legacy diagnostic snapshot; normal checkpoints never flatten world progress.
static func snapshot(game_id: String, state: State) -> Dictionary:
	var data := _header(game_id, state)
	data.version = LEGACY_VERSION
	data.defeated = state.world_progress.all_keys()
	return data

## The backup is the last validated primary generation, never an unvalidated temp file.
static func backup_path(path: String) -> String:
	return path + ".bak"

static func has_save(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(backup_path(path))

static func write(path: String, game: Dictionary, state: State) -> bool:
	if not state.can_manage_equipment():
		return false
	for id: String in state.world_progress.dirty:
		if not state.validate_progress_records(id, state.world_progress.dirty[id]):
			return false
	var storage := WorldStore.new(path)
	# Produce immutable objects first, without changing the live root.
	var result := state.world_progress.checkpoint(storage)
	if not result.ok:
		return false
	var data := _header(game.id, state)
	data["world_root"] = result.root
	# Validate the full new generation (header, hashes and map references)
	# before changing either published header.
	if restore(data, game, null, path).is_empty():
		return false
	var encoded := JSON.stringify(data)
	if encoded.to_utf8_buffer().size() > Reader.MAX_BYTES:
		return false
	# Rotate only a fully validated primary. A bad referenced object is
	# treated just like a damaged header.
	if FileAccess.file_exists(path):
		var previous := Reader.read_json(path, true)
		if previous.ok and not restore(previous.data, game, null, path).is_empty():
			if not _write_atomic(backup_path(path), previous.source):
				return false
	if not _write_atomic(path, encoded):
		return false
	state.world_progress.attach(storage, result.root)
	# Checkpoint publication is final. Maintenance is best effort: a failed
	# sweep never changes the save outcome or clears unsaved gameplay data.
	collect_garbage(path, game.id, state)
	return true

## Read only the generation metadata needed for reachability. Even a header
## with unusable party data protects its referenced graph. Malformed metadata,
## unknown formats and unsafe header paths prevent any sweep.
static func _maintenance_header(path: String, game_id: String, store: WorldStore, optional: bool) -> Dictionary:
	var parent := DirAccess.open(path.get_base_dir())
	var name := path.get_file()
	if parent == null or parent.is_link(name) or parent.dir_exists(name):
		return {"ok": false}
	if not parent.file_exists(name):
		return {"ok": optional, "present": false, "fingerprint": "", "root": ""}
	var read := Reader.read_json(path, true)
	if not read.ok or not read.data is Dictionary:
		return {"ok": false}
	var data: Dictionary = read.data
	if data.get("game_id") != game_id or not _integer(data.get("version"), LEGACY_VERSION, VERSION):
		return {"ok": false}
	var root := ""
	if int(data.version) == VERSION:
		if data.has("defeated") or not data.get("world_root") is String or not store.valid_root(data.world_root):
			return {"ok": false}
		root = data.world_root
	elif data.has("world_root") or not data.get("defeated") is Array:
		return {"ok": false}
	return {"ok": true, "present": true, "fingerprint": read.source.sha256_text(), "root": root}

## Slot-scoped maintenance. The active session root is protected even when it
## is not one of the two currently published generations. Call on the same
## thread as checkpoint writes; multiple processes writing a slot are not supported.
static func collect_garbage(path: String, game_id: String, state: State = null, budget: int = WorldCleanup.DELETE_BUDGET) -> Dictionary:
	var store := WorldStore.new(path)
	var primary := _maintenance_header(path, game_id, store, false)
	var backup := _maintenance_header(backup_path(path), game_id, store, true)
	if not primary.ok or not backup.ok:
		return {"ok": false, "removed": 0, "limited": false, "reason": "unverified save header"}
	var roots: Array = [primary.root]
	if backup.root not in roots:
		roots.append(backup.root)
	var active_root := ""
	if state != null:
		active_root = state.world_progress.root
		if not active_root.is_empty() and (state.world_progress.store == null or state.world_progress.store.directory != store.directory):
			return {"ok": false, "removed": 0, "limited": false, "reason": "active root belongs to another slot"}
		if active_root not in roots:
			roots.append(active_root)
	var unchanged := func() -> bool:
		return _maintenance_header(path, game_id, store, false) == primary and _maintenance_header(backup_path(path), game_id, store, true) == backup and (state == null or state.world_progress.root == active_root)
	return WorldCleanup.new(store).collect(roots, unchanged, budget)

static func _write_atomic(path: String, encoded: String) -> bool:
	if encoded.to_utf8_buffer().size() > Reader.MAX_BYTES:
		return false
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(encoded)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(temp)
		return false
	error = DirAccess.rename_absolute(temp, path)
	if error != OK:
		DirAccess.remove_absolute(temp)
	return error == OK

static func _read_one(path: String, game: Dictionary, localization: RefCounted, slot: String) -> Dictionary:
	var result := Reader.read_json(path)
	if not result.ok:
		return {}
	return restore(result.data, game, localization, slot)

static func read(path: String, game: Dictionary, localization: RefCounted = null) -> Dictionary:
	var result := _read_one(path, game, localization, path)
	if not result.is_empty():
		return result
	result = _read_one(backup_path(path), game, localization, path)
	if not result.is_empty():
		result.state.message = result.state.catalog.text("save_recovered")
		result["recovered"] = true
	return result

static func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float):
		return false
	return is_finite(float(value)) and value >= minimum and value <= maximum and value == floor(value)

static func _rng_value(value: Variant) -> bool:
	return value is String and value.is_valid_int() and str(value.to_int()) == value

static func restore(data: Variant, game: Dictionary, localization: RefCounted = null, save_path: String = "") -> Dictionary:
	if not data is Dictionary or not _integer(data.get("version"), LEGACY_VERSION, VERSION) or data.get("game_id") != game.id:
		return {}
	var presentation: Dictionary = game.modules.get("presentation", {})
	var locale = data.get("locale", presentation.get("locale", "en"))
	if not locale is String or not GameLocalization.supports(presentation, locale):
		return {}
	game = GameLocalization.apply(game, locale, false)
	if localization == null or localization.locale != locale:
		localization = TextCatalog.new(game.modules.get("presentation", {}))
	var party_config: Dictionary = game.modules.party
	var config: Dictionary = game.modules.adventure
	var heroes: Variant = data.get("members")
	if not heroes is Array or heroes.size() != int(party_config.size):
		return {}
	var roster := Roster.new()
	roster.setup(party_config)
	var seen := {}
	for i in heroes.size():
		var hero: Variant = heroes[i]
		if not hero is Dictionary or not hero.get("class_id") is String:
			return {}
		var id: String = hero.class_id
		if not roster.classes_by_id.has(id) or (not party_config.allow_duplicates and seen.has(id)):
			return {}
		seen[id] = true
		roster.choices[i] = id
	var party := roster.snapshot()
	var state := State.new()
	state.setup(config, party, -1, localization)
	if not state.has_active_map():
		return {}
	var map_id: Variant = data.get("map_id")
	var position: Variant = data.get("position")
	if not map_id is String or not position is Array or position.size() != 2:
		return {}
	if not _integer(position[0], 0, 100000) or not _integer(position[1], 0, 100000):
		return {}
	var cell := Vector2i(int(position[0]), int(position[1]))
	var map := state.map_for(map_id)
	if map.is_empty():
		return {}
	var symbol := State.tile_in(map.rows, cell)
	if not State.is_ground(map, symbol) and symbol != "M":
		return {}
	if int(data.version) == LEGACY_VERSION:
		if data.has("world_root") or not data.get("defeated") is Array:
			return {}
		var seen_keys := {}
		for key: Variant in data.defeated:
			if not key is String or seen_keys.has(key) or not state.mark_defeated(key):
				return {}
			seen_keys[key] = true
	else:
		if save_path.is_empty() or data.has("defeated") or not data.get("world_root") is String:
			return {}
		var storage := WorldStore.new(save_path)
		if not storage.verify(data.world_root, state.validate_progress_records):
			return {}
		state.world_progress.attach(storage, data.world_root)
	if state.world_progress.records_for(map_id) == null:
		return {}
	if symbol == "M" and not state.encounter_defeated(map_id, cell.x, cell.y):
		return {}
	var inventory: Variant = data.get("inventory")
	if not inventory is Dictionary or not _integer(data.get("gold"), 0, Currency.MAX_BALANCE):
		return {}
	for id: String in inventory:
		if not _integer(inventory[id], 1, state.equipment.MAX_QUANTITY) or not state.equipment.add(id, int(inventory[id])):
			return {}
	var front_count := 0
	var living := 0
	var progression: Dictionary = config.get("progression", {})
	var max_level := int(progression.get("max_level", 1))
	for i in heroes.size():
		var hero: Dictionary = heroes[i]
		var member: Dictionary = state.members[i]
		if hero.get("row") not in ["front", "back"] or not _integer(hero.get("level"), 1, max_level):
			return {}
		var level := int(hero.level)
		var min_xp := Progression.threshold(level, progression) if not progression.is_empty() else 0
		var max_xp := Progression.threshold(level + 1, progression) - 1 if level < max_level else min_xp
		if not _integer(hero.get("xp"), min_xp, max_xp):
			return {}
		var attributes: Variant = hero.get("attributes")
		if not attributes is Dictionary or attributes.size() != member.attributes.size():
			return {}
		for attr: Dictionary in party_config.attributes:
			if not _integer(attributes.get(attr.id), int(attr.minimum), int(attr.maximum)):
				return {}
			member.attributes[attr.id] = int(attributes[attr.id])
		member.row = hero.row
		front_count += int(hero.row == "front")
		member.level = level
		member.xp = int(hero.xp)
		var equipped: Variant = hero.get("equipment")
		if not equipped is Dictionary:
			return {}
		member.equipment = {}
		for slot: String in equipped:
			if not equipped[slot] is String or not state.equipment.can_equip(member, slot, equipped[slot]):
				return {}
			member.equipment[slot] = equipped[slot]
		member.max_hp = PartyResources.health_max(member, config, state.equipment)
		if not _integer(hero.get("hp"), 0, int(member.max_hp)):
			return {}
		member.hp = int(hero.hp)
		living += int(member.hp > 0)
		if config.has("mana"):
			member.max_mp = state._mana_max(member)
			if not _integer(hero.get("mp"), 0, int(member.max_mp)):
				return {}
			member.mp = int(hero.mp)
	if front_count != int(party_config.front_row_size) or living == 0:
		return {}
	if not _integer(data.get("safe_steps"), 0, int(map.get("random_encounters", {}).get("safe_steps", 0))):
		return {}
	if not _rng_value(data.get("encounter_rng")) or not _rng_value(data.get("reward_rng")):
		return {}
	state.map_id = map_id
	state.active_area = map
	state.player = cell
	state.gold = int(data.gold)
	state.random_encounters.safe_steps_remaining = int(data.safe_steps)
	state.random_encounters.rng.state = data.encounter_rng.to_int()
	state.reward_rng.state = data.reward_rng.to_int()
	state.message = state.catalog.text("save_loaded")
	return {"state": state, "party": party, "locale": locale}
