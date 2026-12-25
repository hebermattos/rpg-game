extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const Adventure = preload("res://engine/adventure/adventure_state.gd")
const Table = preload("res://engine/adventure/encounter_table.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	var data := Loader.load_manifest("res://games/demo/game.json")
	if not data.ok:
		quit(1)
		return
	var config: Dictionary = data.data.modules.adventure.duplicate(true)
	config.start_map = "village" # Exercise the existing district and outskirts route.
	var roster := Roster.new()
	roster.setup(data.data.modules.party)
	check(config.enemies.size() == 3, "three monsters")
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
	check(_valid_reward(state.gold - first_balance, first_enemy) and state.defeated.is_empty(), "reward without marking fixed monsters defeated")
	for i in 5:
		check(state.move(Vector2i.LEFT if i % 2 == 0 else Vector2i.RIGHT) and state.battle == null, "safe steps after combat")
	check(state.move(Vector2i.RIGHT) and state.battle != null, "repeated random encounters")
	var second_balance := state.gold
	var second_enemy: Dictionary = state.battle.enemy.duplicate(true)
	while state.battle != null:
		state.combat_action("attack")
	check(_valid_reward(state.gold - second_balance, second_enemy) and state.defeated.is_empty(), "repeated reward")
	var invalid: Dictionary = config.duplicate(true)
	invalid.maps[2].random_encounters.pool[0].enemy = "missing"
	check(not Adventure.validate_config(invalid, data.data.modules.party).is_empty(), "unknown pool enemy rejected")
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
