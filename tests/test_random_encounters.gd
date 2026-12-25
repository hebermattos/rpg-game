extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const Adventure = preload("res://engine/adventure/adventure_state.gd")
const Timeline = preload("res://engine/presentation/battle_animation.gd")
const Motion = preload("res://engine/presentation/pixel_motion.gd")
const Table = preload("res://engine/adventure/encounter_table.gd")
const Battle = preload("res://engine/combat/turn_battle.gd")
const Equipment = preload("res://engine/party/equipment.gd")

class CountingEquipment extends Equipment:
	var attribute_reads := 0

	func effective_attributes(member: Dictionary) -> Dictionary:
		attribute_reads += 1
		return super.effective_attributes(member)

var checks := 0
var failures := 0

func _initialize() -> void:
	var data := Loader.load_manifest("res://games/demo/game.json")
	if not data.ok:
		quit(1)
		return
	var config: Dictionary = data.data.modules.adventure.duplicate(true)
	config.start_map = "village" # Exercise the existing district and outskirts route.
	config.maps[0].edge_exit = {"target_map": "outskirts", "target_x": 6, "target_y": 2}
	var roster := Roster.new()
	roster.setup(data.data.modules.party)
	check(config.enemies.size() == 24, "expanded monster catalog")
	var table: Dictionary = config.maps[2].random_encounters
	check(int(table.chance_percent) == 15 and int(table.safe_steps) == 5, "demo frequency")
	var first := Table.new()
	var second := Table.new()
	first.initialize(12345)
	second.initialize(12345)
	var sampled: Dictionary = {}
	var no_encounter := 0
	var same_sequence := true
	for i in 3000:
		var a := first.on_step(table)
		var b := second.on_step(table)
		same_sequence = same_sequence and a == b
		if a.is_empty():
			no_encounter += 1
		else:
			sampled[a] = int(sampled.get(a, 0)) + 1
	check(same_sequence, "seed reproducibility")
	check(sampled.size() == 3, "all three enemies selectable")
	check(sampled["mire_slime"] > sampled["thorn_wolf"] and sampled["thorn_wolf"] > sampled["stone_beetle"], "weighted frequency")
	check(no_encounter > 2300 and no_encounter < 2800, "probability includes no encounter")
	first.reset(table)
	for i in 5:
		check(first.on_step(table).is_empty(), "safe step")
	check(first.safe_steps_remaining == 0, "safe steps consumed")

	table.chance_percent = 100
	table.pool = [{"enemy":"mire_slime", "weight":1}]
	var state := Adventure.new()
	state.setup(config, roster.snapshot(), 42)
	for i in 30:
		state.move(Vector2i.LEFT if i % 2 == 0 else Vector2i.RIGHT)
	check(state.battle == null, "village safe")
	for direction: Vector2i in [Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.DOWN]:
		state.move(direction)
	check(state.map_id == "outskirts" and state.battle == null, "no battle on entering map")
	check(not state.move(Vector2i(-1, -1)) and state.random_encounters.safe_steps_remaining == 5, "invalid move cannot roll")
	for i in 5:
		check(state.move(Vector2i.LEFT if i % 2 == 0 else Vector2i.RIGHT) and state.battle == null, "outdoor safe grace period")
	check(state.move(Vector2i.RIGHT) and state.battle != null, "random battle after stepping")
	check(state.encounter_key.is_empty(), "random encounters have no fixed tile key")
	var first_balance := state.gold
	var first_enemy: Dictionary = state.battle.enemy.duplicate(true)
	while state.battle != null:
		state.combat_action("attack")
	check(_valid_reward(state.gold - first_balance, first_enemy) and state.world_progress.all_keys().is_empty(), "reward without marking fixed monsters defeated")
	for i in 5:
		check(state.move(Vector2i.LEFT if i % 2 == 0 else Vector2i.RIGHT) and state.battle == null, "safe steps after combat")
	check(state.move(Vector2i.RIGHT) and state.battle != null, "repeated random encounters")
	var second_balance := state.gold
	var second_enemy: Dictionary = state.battle.enemy.duplicate(true)
	while state.battle != null:
		state.combat_action("attack")
	check(_valid_reward(state.gold - second_balance, second_enemy) and state.world_progress.all_keys().is_empty(), "repeated reward")
	var invalid: Dictionary = config.duplicate(true)
	invalid.maps[2].random_encounters.pool[0].enemy = "missing"
	check(not Adventure.validate_config(invalid, data.data.modules.party).is_empty(), "unknown pool enemy rejected")
	_check_groups(data.data.modules.adventure, roster.snapshot())
	_check_round_cache()
	print("%d random encounter checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)

func _valid_reward(amount: int, enemy: Dictionary) -> bool:
	var base := int(enemy.reward_gold)
	var variance := int(enemy.get("reward_gold_variance", 0))
	return amount >= maxi(0, base - variance) and amount <= mini(99999, base + variance)

func _check_groups(config: Dictionary, party: Array[Dictionary]) -> void:
	var table: Dictionary = config.maps.filter(func(area: Dictionary) -> bool: return area.id == "island")[0].random_encounters.duplicate(true)
	table.chance_percent = 100
	var sampler := Table.new()
	sampler.initialize(712)
	for zone in [1, 2, 3]:
		var largest := 0
		var valid := true
		var leaders := {}
		for i in 1000:
			var group := sampler.group_on_step(table, zone)
			largest = maxi(largest, group.size())
			leaders[group[0]] = true
			for entry: Dictionary in table.pool:
				if entry.enemy == group[0]:
					valid = valid and int(entry.get("min_zone_level", 1)) <= zone
		check(valid and largest == [3, 4, 9][zone - 1], "Area-specific group limits: zone %d" % zone)
		var eligible := 0
		for entry: Dictionary in table.pool:
			if int(entry.get("min_zone_level", 1)) <= zone:
				eligible += 1
		check(leaders.size() == eligible, "Every eligible monster formation is reachable in zone %d" % zone)
		if zone == 3:
			check(leaders.size() == config.enemies.size(), "Every monster is available in the island pool")
	var state := Adventure.new()
	state.setup(config, party, 42)
	state._start_group(["glow_mite", "glow_mite", "glow_mite", "glow_mite", "glow_mite", "glow_mite", "glow_mite", "glow_mite", "glow_mite"])
	var battle = state.battle
	check(battle.enemies.size() == 9 and battle.enemy_health.size() == 9, "Nine independent enemy slots")
	check(battle.select_enemy(8) and not battle.select_enemy(9), "Explicit target selection is bounded")
	var initial: Array[int] = battle.enemy_health.duplicate()
	var hero_hp: Array[int] = []
	for member: Dictionary in state.members:
		hero_hp.append(int(member.hp))
	check(state.combat_action("attack") and battle.enemy_health[8] < initial[8] and battle.enemy_health[0] == initial[0], "Attack affects only selected enemy")
	check(battle.last_events[0].target == -9, "Ninth enemy has a unique animation actor")
	var timeline := Timeline.new()
	var motion := Motion.new()
	motion.setup({})
	timeline.start_group(hero_hp, initial, battle.last_events, motion)
	check(timeline.enemy_health == battle.enemy_health, "Animation tracks each enemy independently")
	check(state.battle != null and not battle.select_enemy(8), "Defeated target cannot be selected; combat continues")
	var attacks := 0
	while battle.turn != 0:
		state.combat_action("defend")
	for event: Dictionary in battle.last_events:
		if event.actor < 0:
			attacks += 1
	check(attacks == 8, "Every living enemy gets a turn")
	var gold_before := state.gold
	var xp_before := int(state.members[0].xp)
	for i in 100:
		if state.battle == null:
			break
		state.combat_action("attack")
	check(battle.outcome == "victory" and state.battle == null, "Victory requires defeating all nine enemies")
	check(state.gold - gold_before >= 9 and state.gold - gold_before <= 27, "Gold rewards sum all enemies")
	check(int(state.members[0].xp) - xp_before == 36, "XP rewards sum all enemies")


func _check_round_cache() -> void:
	var service := CountingEquipment.new()
	var party: Array[Dictionary] = [
		{"class_name": "Front A", "hp": 1, "max_hp": 1, "attributes": {"power": 2, "magic": 3, "guard": 0}},
		{"class_name": "Front B", "hp": 100, "max_hp": 100, "attributes": {"power": 2, "magic": 3, "guard": 0}},
		{"class_name": "Back", "row": "back", "hp": 100, "max_hp": 100, "attributes": {"power": 2, "magic": 3, "guard": 0}}
	]
	var rules := {"attack_attributes": ["power", "magic"], "defense_attribute": "guard", "formation": {"front_target_weight": 2}}
	var definitions: Array[Dictionary] = []
	for i in 9:
		definitions.append({"id": "enemy", "name": "Test enemy", "hp": 100, "attack": 2, "defense": 0})
	var battle := Battle.new()
	battle.setup_group(party, definitions, rules, null, service)
	check(battle.act("attack") and service.attribute_reads == 1 and battle.enemy_hp == 97, "Basic attack calculates equipped attributes once")
	battle.act("defend")
	battle.act("defend")
	var actual: Array[int] = []
	for event: Dictionary in battle.last_events:
		if event.actor < 0:
			actual.append(event.target)
	check(actual == [0, 1, 2, 1, 1, 2, 1, 1, 2] and party[0].hp == 0, "Enemy target weights and ordering survive a knockout")
	check(service.attribute_reads == 4, "Nine attacks compute defense at most once per targeted hero")
	check(party[1].hp == 95 and party[2].hp == 97, "Repeated enemy attacks retain defense and HP effects")
