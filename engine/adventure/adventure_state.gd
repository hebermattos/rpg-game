extends RefCounted
## Map transitions, paid healing, and encounter lifecycle; independent of presentation.

const RoamingNpcs = preload("res://engine/adventure/roaming_npcs.gd")
const TextCatalog = preload("res://engine/content/text_catalog.gd")
const Equipment = preload("res://engine/party/equipment.gd")
const Progression = preload("res://engine/party/progression.gd")
const TurnBattle = preload("res://engine/combat/turn_battle.gd")
const ZoneRules = preload("res://engine/adventure/zone_rules.gd")
const EncounterTable = preload("res://engine/adventure/encounter_table.gd")
var config: Dictionary
var maps: Dictionary = {}
var enemies: Dictionary = {}
var map_id: String
var player: Vector2i
var members: Array[Dictionary] = []
var gold := 0
var healer: Dictionary = {}
var shop: Dictionary = {}
var shop_member := -1
var shop_pending := false
var roaming_npcs := RoamingNpcs.new()
var npc_dialogue_active := false
var equipment = Equipment.new()
var battle: RefCounted
var encounter_key := ""
var random_encounters := EncounterTable.new()
var reward_rng := RandomNumberGenerator.new()
var defeated: Dictionary = {}
var message := ""
var catalog: RefCounted = TextCatalog.new()
var game_over := false

static func tile_in(rows: Array, at: Vector2i) -> String:
	if at.y < 0 or at.y >= rows.size() or at.x < 0 or at.x >= rows[at.y].length():
		return "#"
	return rows[at.y][at.x]

## Ordinary traversable terrain accepts arrival/save positions; event tiles are separate.
static func is_ground(map: Dictionary, symbol: String) -> bool:
	return symbol in [".", "P"] or bool(map.get("terrain", {}).get(symbol, {}).get("walkable", false))

static func is_walkable(map: Dictionary, symbol: String) -> bool:
	return is_ground(map, symbol) or symbol in ["D", "H", "M", "S"]

static func allows_encounters(map: Dictionary, symbol: String) -> bool:
	return symbol in [".", "P"] or (is_ground(map, symbol) and bool(map.get("terrain", {}).get(symbol, {}).get("encounters", false)))

static func validate_config(data: Dictionary, party: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var loadout_service := Equipment.new()
	var items: Array = []
	for group: Array in data.get("equipment_catalogs", []):
		items.append_array(group)
	if not loadout_service.setup(items):
		errors.append("Adventure: duplicate equipment ID")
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
	for map: Dictionary in data.maps:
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
	if not map_index.has(data.start_map):
		errors.append("Adventure: unknown starting map")
	for map: Dictionary in data.maps:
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
			if not map_index.has(exit.target_map):
				errors.append("Adventure: unknown edge exit destination")
			elif not is_ground(map_index[exit.target_map], tile_in(map_index[exit.target_map].rows, Vector2i(int(exit.target_x), int(exit.target_y)))):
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
				if tile_in(rows, at) != symbol or used.has(at):
					errors.append("Adventure: invalid or duplicate %s tile in '%s'" % [symbol, map.id])
				used[at] = true
				if collection == "portals":
					if not map_index.has(event.target_map):
						errors.append("Adventure: unknown portal destination")
					elif not is_ground(map_index[event.target_map], tile_in(map_index[event.target_map].rows, Vector2i(int(event.target_x), int(event.target_y)))):
						errors.append("Adventure: invalid portal destination tile")
				elif collection == "encounters" and not enemy_index.has(event.enemy):
					errors.append("Adventure: unknown encounter enemy")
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
				var symbol := tile_in(rows, at)
				if symbol == "P" or not is_ground(map, symbol) or patrol_cells.has(at):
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

func setup(data: Dictionary, party: Array[Dictionary], random_seed: int = -1, localization: RefCounted = null) -> void:
	if localization != null:
		catalog = localization
	config = data.duplicate()
	config.erase("visuals")
	config = config.duplicate(true)
	maps.clear()
	enemies.clear()
	defeated.clear()
	healer.clear()
	shop.clear()
	shop_member = -1
	shop_pending = false
	roaming_npcs = RoamingNpcs.new()
	roaming_npcs.initialize(random_seed)
	npc_dialogue_active = false
	var items: Array = []
	for group: Array in config.get("equipment_catalogs", []):
		items.append_array(group)
	equipment.setup(items)
	battle = null
	encounter_key = ""
	random_encounters.initialize(random_seed)
	if random_seed == -1:
		reward_rng.randomize()
	else:
		reward_rng.seed = random_seed
	game_over = false
	gold = int(config.starting_gold)
	members = party.duplicate(true)
	for member: Dictionary in members:
		member.equipment = {}
		for slot: String in member.get("starting_equipment", {}):
			var id: String = member.starting_equipment[slot]
			if equipment.can_equip(member, slot, id):
				equipment.add(id)
				equipment.equip(member, slot, id)
		member.max_hp = maxi(1, int(equipment.effective_attributes(member)[config.vitality_attribute]) * int(config.hp_per_vitality))
		member.hp = member.max_hp
		if config.has("mana"):
			member.max_mp = _mana_max(member)
			member.mp = member.max_mp
	for map: Dictionary in config.maps:
		maps[map.id] = map
	for enemy: Dictionary in config.enemies:
		enemies[enemy.id] = enemy
	map_id = config.start_map
	random_encounters.reset(current_map().get("random_encounters", {}))
	for y in current_map().rows.size():
		var x: int = current_map().rows[y].find("P")
		if x >= 0:
			player = Vector2i(x, y)
			break
	message = catalog.text("explore")

func _mana_max(member: Dictionary) -> int:
	var rule: Dictionary = config.mana
	return maxi(0, int(rule.base) + int(equipment.effective_attributes(member)[rule.attribute]) * int(rule.per_attribute) + (int(member.get("level", 1)) - 1) * int(rule.per_level) + int(equipment.modifiers(member).get("max_mp", 0)))

func current_map() -> Dictionary:
	return maps[map_id]

func active_npcs() -> Array[Dictionary]:
	if not maps.has(map_id):
		return []
	roaming_npcs.sync(current_map(), player)
	return roaming_npcs.actors

func advance_npcs() -> bool:
	if not maps.has(map_id) or not can_manage_equipment():
		return false
	active_npcs()
	return roaming_npcs.advance(player)

## Interact only with a directly adjacent target; never move or roll an encounter.
func interact(direction: Vector2i) -> bool:
	if not maps.has(map_id) or not can_manage_equipment() or absi(direction.x) + absi(direction.y) != 1:
		return false
	var destination := player + direction
	var symbol := tile_in(current_map().rows, destination)
	active_npcs()
	var npc := roaming_npcs.at(destination)
	if not npc.is_empty():
		npc_dialogue_active = true
		message = catalog.text("npc_speaks", [npc.definition.name, npc.definition.dialogue])
		return true
	if symbol == "S":
		for event: Dictionary in current_map().get("shops", []):
			if Vector2i(int(event.x), int(event.y)) == destination:
				shop_member = -1
				shop = event.duplicate(true)
				shop.stock = ZoneRules.stock(equipment.catalog, zone_level(), config.get("shop_rules", {}), shop.stock, shop.get("automatic_stock", false))
				shop_pending = true
				message = ""
				return true
		return false
	if symbol == "H":
		for event: Dictionary in current_map().healers:
			if Vector2i(int(event.x), int(event.y)) == destination:
				healer = event.duplicate(true)
				message = catalog.text("treatment_cost", [healer.name, int(healer.cost)])
				return true
	return false

func move(direction: Vector2i) -> bool:
	if not maps.has(map_id) or not can_manage_equipment() or absi(direction.x) + absi(direction.y) != 1:
		return false
	var destination := player + direction
	var symbol := tile_in(current_map().rows, destination)
	if not is_walkable(current_map(), symbol) or symbol in ["H", "S"]:
		return false
	active_npcs()
	if not roaming_npcs.at(destination).is_empty():
		return false
	var rows: Array = current_map().rows
	if is_ground(current_map(), symbol) and current_map().has("edge_exit") and (destination.x == 0 or destination.y == 0 or destination.y == rows.size() - 1 or destination.x == rows[destination.y].length() - 1):
		var exit: Dictionary = current_map().edge_exit
		map_id = exit.target_map
		roaming_npcs.map_id = ""
		player = Vector2i(int(exit.target_x), int(exit.target_y))
		random_encounters.reset(current_map().get("random_encounters", {}))
		message = catalog.text("entered", [current_map().name])
		return true
	player = destination
	if symbol == "D":
		for event: Dictionary in current_map().portals:
			if Vector2i(int(event.x), int(event.y)) == destination:
				map_id = event.target_map
				roaming_npcs.map_id = ""
				player = Vector2i(int(event.target_x), int(event.target_y))
				random_encounters.reset(current_map().get("random_encounters", {}))
				message = catalog.text("entered", [current_map().name])
				break
	elif symbol == "M":
		var key := "%s:%d:%d" % [map_id, player.x, player.y]
		if not defeated.has(key):
			for event: Dictionary in current_map().encounters:
				if Vector2i(int(event.x), int(event.y)) == destination:
					_start_battle(event.enemy, key)
					break
	elif allows_encounters(current_map(), symbol):
		var group := random_encounters.group_on_step(current_map().get("random_encounters", {}), zone_level())
		if not group.is_empty():
			_start_group(group)
	return true

func _start_battle(enemy_id: String, fixed_key: String = "") -> void:
	_start_group([enemy_id], fixed_key)

func _start_group(ids: Array, fixed_key: String = "") -> void:
	if ids.is_empty() or ids.size() > TurnBattle.MAX_ENEMIES:
		return
	var definitions: Array[Dictionary] = []
	for id: String in ids:
		if not enemies.has(id):
			return
		definitions.append(ZoneRules.scaled_enemy(enemies[id], zone_level(), config.get("zone_scaling", {})))
	battle = TurnBattle.new()
	battle.setup_group(members, definitions, config, catalog, equipment)
	encounter_key = fixed_key
	message = battle.message
	if battle.outcome == "defeat":
		game_over = true
		battle = null
		encounter_key = ""

func dismiss_npc_dialogue() -> bool:
	if not npc_dialogue_active:
		return false
	npc_dialogue_active = false
	message = catalog.text("explore")
	return true

func heal(slot: int) -> bool:
	if healer.is_empty() or slot < 0 or slot >= members.size():
		return false
	var member := members[slot]
	var cost := int(healer.cost)
	if int(member.hp) >= int(member.max_hp) and int(member.get("mp", 0)) >= int(member.get("max_mp", 0)):
		message = catalog.text("healthy")
		return false
	if gold < cost:
		message = catalog.text("insufficient_gold")
		return false
	gold -= cost
	member.hp = member.max_hp
	if member.has("max_mp"):
		member.mp = member.max_mp
	message = catalog.text("restored", [member.class_name, cost])
	return true

func close_healer() -> void:
	if healer.is_empty():
		return
	healer.clear()
	message = catalog.text("treatment_finished")

func roll_gold(enemy: Dictionary) -> int:
	var base := int(enemy.reward_gold)
	var variance := int(enemy.get("reward_gold_variance", 0))
	return reward_rng.randi_range(maxi(0, base - variance), mini(99999, base + variance))

func combat_action(command: String) -> bool:
	if battle == null or not battle.act(command):
		return false
	message = battle.message
	if battle.outcome == "victory":
		var reward := 0
		var xp := 0
		for defeated_enemy: Dictionary in battle.enemies:
			reward += roll_gold(defeated_enemy)
			xp += int(defeated_enemy.get("reward_xp", 0))
		gold += reward
		var progression_message := ""
		for member: Dictionary in members:
			var previous_xp := int(member.get("xp", 0))
			var levels := Progression.award(member, xp, config.get("progression", {}), config.vitality_attribute, int(config.hp_per_vitality), int(equipment.modifiers(member).get(config.vitality_attribute, 0)))
			if int(member.get("xp", 0)) > previous_xp:
				progression_message += catalog.text("xp_reward", [member.class_name, int(member.xp) - previous_xp])
			if levels > 0:
				if config.has("mana"):
					var old_max := int(member.max_mp)
					member.max_mp = _mana_max(member)
					member.mp = mini(int(member.max_mp), int(member.mp) + int(member.max_mp) - old_max)
				progression_message += catalog.text("level_up", [member.class_name, member.level])
		if not encounter_key.is_empty():
			defeated[encounter_key] = true
		encounter_key = ""
		random_encounters.reset(current_map().get("random_encounters", {}))
		message += catalog.text("reward", [reward]) + progression_message
		battle = null
	elif battle.outcome == "defeat":
		game_over = true
		battle = null
	return true

func answer_shop(accepted: bool) -> bool:
	if not shop_pending or shop.is_empty() or game_over or battle != null or not healer.is_empty():
		return false
	if accepted:
		shop_pending = false
		message = ""
	else:
		close_shop()
	return true

func select_shop_member(index: int) -> bool:
	if shop_pending or shop.is_empty() or index < 0 or index >= members.size():
		return false
	shop_member = index
	return true

func buy_equipment(id: String, slot: String = "") -> bool:
	if game_over or battle != null or not healer.is_empty() or shop_pending or shop.is_empty() or id not in shop.stock or not equipment.catalog.has(id):
		return false
	var item: Dictionary = equipment.catalog[id]
	if shop_member < 0 or shop_member >= members.size():
		return false
	var member: Dictionary = members[shop_member]
	if int(item.price) < 0 or gold < int(item.price) or member.get("equipment", {}).get(slot, "") == id or not equipment.can_equip(member, slot, id):
		return false
	if not equipment.add(id):
		return false
	if not equipment.equip(member, slot, id):
		equipment.remove(id)
		return false
	_refresh_equipment_resources(member)
	gold -= int(item.price)
	message = catalog.text("shop_purchased", [item.name])
	return true

func sell_equipment(id: String) -> bool:
	if game_over or battle != null or not healer.is_empty() or shop_pending or shop.is_empty() or not equipment.catalog.has(id):
		return false
	var price := int(equipment.catalog[id].sell_price)
	if price < 0 or gold > 9223372036854775807 - price or not equipment.remove(id):
		return false
	gold += price
	message = catalog.text("shop_sold", [equipment.catalog[id].name])
	return true

func close_shop() -> void:
	shop.clear()
	shop_member = -1
	shop_pending = false
	message = catalog.text("shop_left")

func zone_level() -> int:
	var symbol := tile_in(current_map().rows, player)
	return ZoneRules.level_for(config, map_id, current_map().get("terrain", {}).get(symbol, {}))

func _refresh_equipment_resources(member: Dictionary) -> void:
	var old_hp := int(member.max_hp)
	var new_hp := maxi(1, int(equipment.effective_attributes(member)[config.vitality_attribute]) * int(config.hp_per_vitality))
	member.max_hp = new_hp
	if int(member.hp) > 0:
		member.hp = clampi(int(member.hp) + new_hp - old_hp, 1, new_hp)
	if config.has("mana"):
		var old_mp := int(member.max_mp)
		member.max_mp = _mana_max(member)
		member.mp = clampi(int(member.mp) + int(member.max_mp) - old_mp, 0, int(member.max_mp))

func can_manage_equipment() -> bool:
	return battle == null and not game_over and not npc_dialogue_active and healer.is_empty() and shop.is_empty()

func equip_inventory(member_index: int, slot: String, id: String) -> bool:
	if not can_manage_equipment() or member_index < 0 or member_index >= members.size():
		return false
	var member: Dictionary = members[member_index]
	if not equipment.equip(member, slot, id):
		return false
	_refresh_equipment_resources(member)
	return true

func unequip_inventory(member_index: int, slot: String) -> bool:
	if not can_manage_equipment() or member_index < 0 or member_index >= members.size():
		return false
	var member: Dictionary = members[member_index]
	if not equipment.unequip(member, slot):
		return false
	_refresh_equipment_resources(member)
	return true

func swap_formation(index: int, other: int) -> bool:
	if not can_manage_equipment() or index < 0 or other < 0 or index >= members.size() or other >= members.size() or index == other:
		return false
	var row: String = members[index].get("row", "front")
	members[index].row = members[other].get("row", "front")
	members[other].row = row
	return true
