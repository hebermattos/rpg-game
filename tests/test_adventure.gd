extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const Adventure = preload("res://engine/adventure/adventure_state.gd")
const Progression = preload("res://engine/party/progression.gd")
const Battle = preload("res://engine/combat/turn_battle.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	var zones = preload("res://engine/adventure/zone_rules.gd")
	var template := {"hp": 42, "reward_gold": 20, "reward_gold_variance": 5}
	var scaled: Dictionary = zones.scaled_enemy(template, 10, {"enemy_hp": 0.2, "enemy_gold": 0.2})
	check(scaled.hp == 118 and scaled.reward_gold == 56 and scaled.reward_gold_variance == 14 and template.hp == 42, "Zone scaling preserves enemy template")
	var stock: Dictionary = {"rare": {"rarity": "rare", "required_level": 20}, "epic": {"rarity": "epic", "required_level": 35}}
	var rules := {"allowed_rarities": ["rare"], "restrict_by_zone_level": true}
	check(zones.stock(stock, 50, rules, [], true) == ["rare"], "Shop rarity cap")
	check(zones.stock(stock, 10, rules, [], true).is_empty(), "Shop zone level cap")
	var loaded := Loader.load_manifest("res://games/demo/game.json")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	var config: Dictionary = loaded.data.modules.adventure.duplicate(true)
	config.start_map = "village" # Exercise the existing district and outskirts route.
	config.maps[2].random_encounters.chance_percent = 100
	config.maps[2].random_encounters.pool = [{"enemy": "mire_slime", "weight": 1}]
	var roster := Roster.new()
	roster.setup(loaded.data.modules.party)
	var state := Adventure.new()
	state.setup(config, roster.snapshot())
	check(state.map_id == "village" and state.members.size() == 4, "village start")
	for member: Dictionary in state.members:
		check(member.equipment.main_hand == member.starting_equipment.main_hand, "Starting weapon equipped")
	var invalid_party: Dictionary = loaded.data.modules.party.duplicate(true)
	invalid_party.classes[0].starting_equipment.main_hand = "missing"
	check(not Adventure.validate_config(config, invalid_party).is_empty(), "Unknown starter equipment rejected")
	check(state.gold == int(config.starting_gold) and state.members[0].hp == 45, "initial HP and gold")
	for route: Array in [[Vector2i.LEFT, 4], [Vector2i.RIGHT, 8], [Vector2i.DOWN, 2]]:
		state.setup(config, roster.snapshot())
		for i in int(route[1]):
			check(state.move(route[0]), "Walk toward open village edge")
		check(state.map_id == "outskirts" and state.player == Vector2i(6, 2), "Open edge returns to world map")
	state.setup(config, roster.snapshot())
	for direction: Vector2i in [Vector2i.RIGHT, Vector2i.UP, Vector2i.UP, Vector2i.UP, Vector2i.UP, Vector2i.UP]:
		check(state.move(direction), "North edge route")
	check(state.map_id == "outskirts", "North edge returns to world map")
	state.setup(config, roster.snapshot())
	for direction: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i.UP]:
		check(state.move(direction), "clinic route")
	check(state.map_id == "clinic", "enter building")
	for i in 2:
		check(state.move(Vector2i.UP), "approach doctor")
	check(not state.move(Vector2i.UP) and state.healer.is_empty(), "Movement cannot open treatment")
	var doctor_position := state.player
	check(not state.interact(Vector2i.DOWN) and not state.interact(Vector2i(1, 1)), "Action requires a cardinal adjacent target")
	check(state.interact(Vector2i.UP) and not state.healer.is_empty() and state.player == doctor_position, "Doctor interaction via action")
	check(not state.heal(0) and state.gold == int(config.starting_gold), "no charge for healthy member")
	state.close_healer()
	for i in 3:
		check(state.move(Vector2i.DOWN), "exit clinic route")
	check(state.map_id == "village", "return village")
	for direction: Vector2i in [Vector2i.DOWN, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.DOWN]:
		check(state.move(direction), "outskirts route")
	check(state.map_id == "outskirts", "leave village")
	check(state.player == Vector2i(6, 2), "Spawn next to town icon")
	check(state.move(Vector2i.UP) and state.map_id == "village", "Enter town from world map")
	check(state.move(Vector2i.DOWN) and state.map_id == "outskirts", "Return to world map")
	for direction: Vector2i in [Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.DOWN, Vector2i.DOWN]:
		check(state.move(direction), "monster route")
	check(state.battle != null, "monster battle begins")
	check(not state.move(Vector2i.LEFT), "movement blocked in battle")
	var balance_before := state.gold
	var enemy: Dictionary = state.battle.enemy.duplicate(true)
	var reward_base := int(enemy.reward_gold)
	var variance := int(enemy.get("reward_gold_variance", 0))
	var xp_reward := int(enemy.get("reward_xp", 0))
	for i in 4:
		check(state.combat_action("attack"), "first round")
	check(state.members[0].hp < state.members[0].max_hp, "enemy damages hero")
	var actions := 0
	while state.battle != null and actions < 20:
		state.combat_action("attack")
		actions += 1
	check(not state.game_over and state.battle == null and state.gold - balance_before >= maxi(0, reward_base - variance) and state.gold - balance_before <= mini(99999, reward_base + variance), "victory and random reward")
	check(state.members[0].xp == xp_reward and state.members[0].level == 1, "Victory grants experience")
	check(state.message.contains("+%d XP" % xp_reward), "Victory reports XP")
	check(state.move(Vector2i.LEFT) and state.move(Vector2i.RIGHT) and state.battle == null, "safe steps after victory")
	state.current_map().random_encounters.chance_percent = 0
	for direction: Vector2i in [Vector2i.UP, Vector2i.UP, Vector2i.LEFT, Vector2i.LEFT, Vector2i.LEFT, Vector2i.UP, Vector2i.UP]:
		check(state.move(direction), "return to village")
	check(state.map_id == "village", "village return")
	for direction: Vector2i in [Vector2i.LEFT, Vector2i.LEFT, Vector2i.LEFT, Vector2i.UP, Vector2i.UP, Vector2i.UP]:
		check(state.move(direction), "return to doctor")
	check(state.map_id == "clinic", "clinic re-entry")
	for i in 2:
		check(state.move(Vector2i.UP), "approach doctor again")
	check(state.interact(Vector2i.UP), "Action reopens treatment")
	var gold_before_healing := state.gold
	var treatment_cost := int(state.healer.cost)
	check(state.heal(0) and state.gold == gold_before_healing - treatment_cost and state.members[0].hp == state.members[0].max_hp, "paid healing")
	state.members[1].hp = 1
	state.gold = treatment_cost - 1
	check(not state.heal(1) and state.members[1].hp == 1 and state.gold == treatment_cost - 1, "insufficient gold")
	state.gold = treatment_cost
	check(state.heal(1) and state.gold == 0, "exact payment")
	var battle := Battle.new()
	state.setup(config, roster.snapshot())
	battle.setup(state.members, config.enemies[0], config)
	for i in 4:
		check(battle.act("defend"), "defend command")
	check(state.members[0].hp == state.members[0].max_hp - 3, "defense reduces damage")
	var invalid: Dictionary = config.duplicate(true)
	invalid.maps[0].portals[0].target_map = "missing"
	check(not Adventure.validate_config(invalid, loaded.data.modules.party).is_empty(), "invalid portal rejected")
	invalid = config.duplicate(true)
	invalid.maps[0].edge_exit.target_map = "missing"
	check(not Adventure.validate_config(invalid, loaded.data.modules.party).is_empty(), "Unknown edge destination rejected")
	invalid = config.duplicate(true)
	invalid.maps[0].edge_exit.target_x = 0
	invalid.maps[0].edge_exit.target_y = 0
	check(not Adventure.validate_config(invalid, loaded.data.modules.party).is_empty(), "Blocked edge destination rejected")
	var hero: Dictionary = state.members[0].duplicate(true)
	hero.hp = 40
	check(Progression.award(hero, 100, config.progression, "vitality", 5) == 1, "Level up at threshold")
	check(hero.level == 2 and hero.max_hp == 50 and hero.hp == 45, "Level growth preserves damage")
	check(Progression.award(hero, 800, config.progression, "vitality", 5) == 2 and hero.level == 4, "Multiple levels from one reward")
	check(hero.attributes.magic == 2, "Complementary growth after three levels")
	var skill_battle := Battle.new()
	var skill_party: Array[Dictionary] = [hero]
	skill_battle.setup(skill_party, config.enemies[0], config)
	check(skill_battle.available_skills().size() == 1, "Level five skill remains locked")
	Progression.award(hero, 700, config.progression, "vitality", 5)
	check(hero.level == 5 and skill_battle.available_skills().size() == 2, "Level five skill unlocks")
	hero.mp = 0
	check(not skill_battle.act("skill:warrior_mastery_5"), "Insufficient mana rejects skill")
	hero.mp = 10
	check(skill_battle.act("skill:warrior_mastery_5") and hero.mp == 5, "Skill consumes mana")
	check(skill_battle.shields.has(0), "Composite skill creates shield")
	hero.hp = 0
	check(Progression.award(hero, 1000, config.progression, "vitality", 5) == 0 and hero.xp == 1600, "Defeated hero receives no XP")
	state.setup(config, roster.snapshot())
	var item_id := ""
	for id: String in state.equipment.catalog:
		if state.equipment.can_equip(state.members[0], "main_hand", id) and id != state.members[0].equipment.get("main_hand", ""):
			item_id = id
			break
	check(not item_id.is_empty(), "Shop has compatible equipment")
	if not item_id.is_empty():
		state.shop = {"stock": [item_id]}
		var price := int(state.equipment.catalog[item_id].price)
		state.gold = price * 2
		check(not state.buy_equipment(item_id, "main_hand") and state.gold == price * 2, "Purchase requires character selection")
		check(state.select_shop_member(0), "Select shop character")
		var preview: Dictionary = state.equipment.comparison(state.members[0], "main_hand", item_id)
		check(preview.compatible and preview.current.id == state.members[0].starting_equipment.main_hand, "Preview starting equipment slot")
		check(state.buy_equipment(item_id, "main_hand") and state.gold == price, "Purchase deducts gold")
		check(state.members[0].equipment.main_hand == item_id, "Purchase equips selected character")
		preview = state.equipment.comparison(state.members[0], "main_hand", item_id)
		check(preview.current.id == item_id, "Preview reflects equipped item")
		state.close_shop()
		check(state.shop_member == -1, "Closing shop clears selection")
	state.setup(config, roster.snapshot())
	var equipped_hero: Dictionary = state.members[0]
	var base_strength := int(equipped_hero.attributes.strength)
	var base_hp := int(equipped_hero.max_hp)
	var base_mp := int(equipped_hero.max_mp)
	state.equipment.catalog["test_gear"] = {"id": "test_gear", "name": "Test Gear", "slot": "main_hand", "hands": 1, "allowed_classes": [equipped_hero.class_id], "required_level": 1, "price": 1, "modifiers": {"strength": 10, "vitality": 2, "max_mp": 5}}
	state.shop = {"stock": ["test_gear"]}
	state.select_shop_member(0)
	check(state.buy_equipment("test_gear", "main_hand"), "Equip stat test item")
	check(int(equipped_hero.attributes.strength) == base_strength and int(state.equipment.effective_attributes(equipped_hero).strength) == base_strength + 10, "Equipment preserves base attributes")
	check(int(equipped_hero.max_hp) == base_hp + 2 * int(config.hp_per_vitality) and int(equipped_hero.max_mp) == base_mp + 5, "Equipment increases resource limits")
	var equipped_battle := Battle.new()
	equipped_battle.setup(state.members, config.enemies[0], config, null, state.equipment)
	var enemy_hp_before := equipped_battle.enemy_hp
	check(equipped_battle.act("attack") and enemy_hp_before - equipped_battle.enemy_hp == base_strength + 10 - int(config.enemies[0].defense), "Equipment increases attack damage")
	state.setup(config, roster.snapshot())
	var starter: String = state.members[0].equipment.main_hand
	check(state.unequip_inventory(0, "main_hand"), "Unequip outside shop")
	check(int(state.equipment.inventory.get(starter, 0)) == 1, "Unequipped item enters shared inventory")
	check(state.equip_inventory(0, "main_hand", starter), "Equip from shared inventory")
	check(int(state.equipment.inventory.get(starter, 0)) == 0, "Equipping consumes inventory item")
	check(not state.equip_inventory(0, "main_hand", starter), "Cannot duplicate equipped item")
	state.shop = {"stock": [starter]}
	state.select_shop_member(0)
	var balance := state.gold
	check(not state.buy_equipment(starter, "main_hand") and state.gold == balance, "Reject redundant purchase")
	check(not state.sell_equipment(starter) and state.gold == balance, "Cannot sell equipped item")
	check(not state.equipment.remove(starter), "Cannot remove unavailable inventory")
	check(not state.equipment.add(starter, -1), "Reject negative inventory quantity")
	check(state.equipment.add(starter, 2147483647), "Accept maximum inventory quantity")
	check(not state.equipment.add(starter) and int(state.equipment.inventory[starter]) == 2147483647, "Reject inventory overflow")
	check(state.equipment.remove(starter, 2147483647) and not state.equipment.inventory.has(starter), "Remove empty inventory entry")
	state.setup(config, roster.snapshot())
	var formation_battle := Battle.new()
	formation_battle.setup(state.members, config.enemies[0], config)
	check(formation_battle._row_damage(20, {"row": "back"}, false, false) == 10, "Back row melee penalty")
	check(formation_battle._row_damage(20, {"row": "back"}, false, true) == 10, "Back row melee protection")
	check(formation_battle._row_damage(20, {"row": "back"}, true, false) == 20, "Ranged attack ignores row")
	check(state.swap_formation(0, 3) and state.members[0].row == "back" and state.members[3].row == "front", "Swap formation rows")
	print("%d adventure checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)
