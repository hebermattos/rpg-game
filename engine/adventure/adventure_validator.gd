extends RefCounted
## Cross-reference and semantic validation after structural schema validation.

const MapRules = preload("res://engine/adventure/map_rules.gd")
const RoamingNpcs = preload("res://engine/adventure/roaming_npcs.gd")
const Equipment = preload("res://engine/party/equipment.gd")
const ZoneRules = preload("res://engine/adventure/zone_rules.gd")

static func validate_config(data: Dictionary, party: Dictionary, external_lookup: Callable = Callable()) -> Array[String]:
	var errors: Array[String] = []
	var loadout_service := Equipment.new()
	var items: Array = []
	for group: Array in data.get("equipment_catalogs", []):
		for item: Dictionary in group:
			if item.get("type", "") == "consumable":
				errors.append("Adventure: consumables must be in the consumable catalog")
			items.append(item)
	for item: Dictionary in data.get("consumables", []):
		var effect: Dictionary = item.effect
		if int(item.sell_price) > int(item.price):
			errors.append("Adventure: consumable resale exceeds price")
		if (effect.type == "cleanse" and (not effect.has("condition") or effect.has("amount"))) or (effect.type != "cleanse" and (not effect.has("amount") or effect.has("condition"))):
			errors.append("Adventure: invalid consumable effect for %s" % item.id)
		items.append(item)
	if not loadout_service.setup(items):
		errors.append("Adventure: duplicate inventory item ID")
	for job: Dictionary in party.classes:
		var member := {"class_id": job.id, "attributes": job.attributes, "level": 1}
		var loadout: Dictionary = job.get("starting_equipment", {})
		for slot: String in loadout:
			var id: String = loadout[slot]
			if not loadout_service.can_equip(member, slot, id):
				errors.append("Adventure: invalid starting equipment %s for %s" % [id, job.id])
				continue
			loadout_service.add(id)
			loadout_service.equip(member, slot, id)
	var map_index: Dictionary = {}
	var enemy_index: Dictionary = {}
	var attribute_ids: Dictionary = {}
	for attr: Dictionary in party.attributes:
		attribute_ids[attr.id] = true
	for attr: String in [data.vitality_attribute, data.defense_attribute] + data.attack_attributes:
		if not attribute_ids.has(attr):
			errors.append("Adventure: unknown combat attribute '%s'" % attr)
	if data.has("mana") and not attribute_ids.has(data.mana.attribute):
		errors.append("Adventure: unknown mana attribute")
	for enemy: Dictionary in data.enemies:
		if enemy_index.has(enemy.id):
			errors.append("Adventure: duplicate enemy '%s'" % enemy.id)
		enemy_index[enemy.id] = enemy
	for map: Dictionary in data.get("maps", []):
		if map_index.has(map.id):
			errors.append("Adventure: duplicate map '%s'" % map.id)
		map_index[map.id] = map
	var assigned: Dictionary = {}
	var zone_ids: Dictionary = {}
	for zone: Dictionary in data.get("zones", []):
		if zone_ids.has(zone.id):
			errors.append("Adventure: duplicate zone ID")
		zone_ids[zone.id] = true
		if not ZoneRules.valid_level(data, zone.level):
			errors.append("Adventure: invalid zone level for %s (outside character progression range)" % zone.id)
		for id: String in zone.maps:
			if not map_index.has(id) or assigned.has(id):
				errors.append("Adventure: unknown or duplicate zone map %s" % id)
			assigned[id] = true
	if data.has("zones") and assigned.size() != map_index.size():
		errors.append("Adventure: all maps must belong to a zone")
	var lookup := func(id: String) -> Dictionary:
		if map_index.has(id):
			return map_index[id]
		return external_lookup.call(id) if external_lookup.is_valid() else {}
	if lookup.call(data.start_map).is_empty():
		errors.append("Adventure: unknown starting map")
	for map: Dictionary in data.get("maps", []):
		errors.append_array(validate_map(map, data, enemy_index, loadout_service.catalog, lookup))
	return errors

## Local semantic checks are shared by inline and independently loaded maps.
## Streamed cross-map links are checked on arrival and by the authoring validator.
static func validate_map(map: Dictionary, data: Dictionary, enemy_index: Dictionary, items: Dictionary, lookup: Callable = Callable()) -> Array[String]:
	var errors: Array[String] = []
	if map.has("zone_level") and not ZoneRules.valid_level(data, map.zone_level):
		errors.append("Adventure: invalid map zone level in '%s'" % map.id)
	var pool_ids: Dictionary = {}
	for entry: Dictionary in map.get("random_encounters", {}).get("pool", []):
		if not enemy_index.has(entry.enemy):
			errors.append("Adventure: unknown random encounter enemy '%s'" % entry.enemy)
		if pool_ids.has(entry.enemy):
			errors.append("Adventure: duplicate random encounter enemy '%s'" % entry.enemy)
		pool_ids[entry.enemy] = true
		for ally: String in entry.get("allies", []):
			if not enemy_index.has(ally):
				errors.append("Adventure: unknown random encounter ally '%s'" % ally)
		if not ZoneRules.valid_level(data, entry.get("min_zone_level", 1)):
			errors.append("Adventure: invalid minimum encounter zone level")
	var rows: Array = map.rows
	var width: int = rows[0].length()
	if map.has("edge_exit"):
		var exit: Dictionary = map.edge_exit
		if lookup.is_valid():
			var destination: Dictionary = lookup.call(exit.target_map)
			if destination.is_empty():
				errors.append("Adventure: unknown edge exit destination")
			elif not valid_arrival(destination, exit):
				errors.append("Adventure: invalid edge exit destination tile")
	var definitions: Dictionary = map.get("terrain", {})
	for symbol: String in definitions:
		if definitions[symbol].has("zone_level"):
			if not definitions[symbol].walkable or not ZoneRules.valid_level(data, definitions[symbol].zone_level):
				errors.append("Adventure: invalid terrain zone level in '%s': %s" % [map.id, symbol])
		if not definitions[symbol].walkable and definitions[symbol].get("encounters", false):
			errors.append("Adventure: blocked terrain cannot trigger encounters in '%s': %s" % [map.id, symbol])
	var unknown := {}
	for row: String in rows:
		for symbol: String in row:
			if symbol not in [".", "#", "P", "D", "H", "M", "S"] and not definitions.has(symbol):
				unknown[symbol] = true
	for symbol: String in unknown:
		errors.append("Adventure: undefined terrain in '%s': %s" % [map.id, symbol])
	var spawns := 0
	var used: Dictionary = {}
	for row: String in rows:
		if row.length() != width:
			errors.append("Adventure: uneven rows in '%s'" % map.id)
		spawns += row.count("P")
	if spawns != 1:
		errors.append("Adventure: expected one spawn in '%s'" % map.id)
	for collection: String in ["portals", "healers", "encounters", "shops"]:
		var symbol: String = {"portals":"D", "healers":"H", "encounters":"M", "shops":"S"}[collection]
		for event: Dictionary in map.get(collection, []):
			var at := Vector2i(int(event.x), int(event.y))
			if MapRules.tile_in(rows, at) != symbol or used.has(at):
				errors.append("Adventure: invalid or duplicate %s tile in '%s'" % [symbol, map.id])
			used[at] = true
			if collection == "portals" and lookup.is_valid():
				var destination: Dictionary = lookup.call(event.target_map)
				if destination.is_empty():
					errors.append("Adventure: unknown portal destination")
				elif not valid_arrival(destination, event):
					errors.append("Adventure: invalid portal destination tile")
			elif collection == "encounters" and not enemy_index.has(event.enemy):
				errors.append("Adventure: unknown encounter enemy")
	for shop: Dictionary in map.get("shops", []):
		for id: String in shop.stock:
			var item: Dictionary = items.get(id, {})
			if item.is_empty() or (item.get("type", "") == "consumable") != (shop.get("kind", "equipment") == "consumables"):
				errors.append("Adventure: incompatible or unknown shop stock %s" % id)
	var npc_ids: Dictionary = {}
	var patrol_cells: Dictionary = {}
	for npc: Dictionary in map.get("npcs", []):
		if npc_ids.has(npc.id):
			errors.append("Adventure: duplicate NPC ID in '%s'" % map.id)
		npc_ids[npc.id] = true
		if npc.has("spawn") == npc.has("route"):
			errors.append("Adventure: NPC must define exactly one spawn or route in '%s'" % map.id)
			continue
		var previous := Vector2i(-1, -1)
		var points: Array = [npc.spawn] if npc.has("spawn") else npc.route
		for point: Array in points:
			var at := Vector2i(int(point[0]), int(point[1]))
			var symbol := MapRules.tile_in(rows, at)
			if symbol == "P" or not MapRules.is_ground(map, symbol) or patrol_cells.has(at):
				errors.append("Adventure: invalid or overlapping NPC patrol cell in '%s'" % map.id)
			if previous.x >= 0 and (absi(at.x - previous.x) + absi(at.y - previous.y)) != 1:
				errors.append("Adventure: non-adjacent NPC patrol cells in '%s'" % map.id)
			if npc.has("spawn") and (not RoamingNpcs.can_roam(map, at) or RoamingNpcs.neighbors(map, at).is_empty()):
				errors.append("Adventure: NPC spawn must have accessible wandering terrain in '%s'" % map.id)
			patrol_cells[at] = true
			previous = at
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] in ["D", "H", "M", "S"] and not used.has(Vector2i(x, y)):
				errors.append("Adventure: event tile without definition in '%s'" % map.id)
	return errors

static func valid_arrival(map: Dictionary, event: Dictionary) -> bool:
	return MapRules.is_ground(map, MapRules.tile_in(map.rows, Vector2i(int(event.target_x), int(event.target_y))))
