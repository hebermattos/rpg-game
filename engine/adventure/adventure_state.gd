extends RefCounted
## Map transitions, paid healing, and encounter lifecycle; independent of presentation.

const AdventureValidator = preload("res://engine/adventure/adventure_validator.gd")
const MapRules = preload("res://engine/adventure/map_rules.gd")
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

# Compatibility entry points for consumers of the adventure model.
static func tile_in(rows: Array, at: Vector2i) -> String:
	return MapRules.tile_in(rows, at)

static func is_ground(map: Dictionary, symbol: String) -> bool:
	return MapRules.is_ground(map, symbol)

static func is_walkable(map: Dictionary, symbol: String) -> bool:
	return MapRules.is_walkable(map, symbol)

static func allows_encounters(map: Dictionary, symbol: String) -> bool:
	return MapRules.allows_encounters(map, symbol)

static func validate_config(data: Dictionary, party: Dictionary) -> Array[String]:
	return AdventureValidator.validate_config(data, party)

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
	if is_ground(current_map(), symbol) and current_map().has("edge_exit") and MapRules.is_edge(rows, destination):
		var exit: Dictionary = current_map().edge_exit
		_enter_map(exit)
		return true
	player = destination
	if symbol == "D":
		for event: Dictionary in current_map().portals:
			if Vector2i(int(event.x), int(event.y)) == destination:
				_enter_map(event)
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

func _enter_map(destination: Dictionary) -> void:
	map_id = destination.target_map
	roaming_npcs.map_id = ""
	player = Vector2i(int(destination.target_x), int(destination.target_y))
	random_encounters.reset(current_map().get("random_encounters", {}))
	message = catalog.text("entered", [current_map().name])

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
