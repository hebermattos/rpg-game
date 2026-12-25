extends SceneTree

const Battle = preload("res://engine/combat/turn_battle.gd")
const Modifiers = preload("res://engine/combat/battle_modifiers.gd")
const Loader = preload("res://engine/content/manifest_loader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const SkillDetails = preload("res://engine/presentation/skill_details.gd")
const UiSettings = preload("res://engine/presentation/ui_settings.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)

func effect(kind: String, stat: String, percent: int, target: String, rounds: int = 3) -> Dictionary:
	return {"type": kind, "stat": stat, "percent": percent, "target": target, "rounds": rounds}

func _run() -> void:
	var modifiers := Modifiers.new()
	var attack := effect("buff", "attack", 25, "self")
	var defense := effect("debuff", "defense", 20, "enemy")
	modifiers.apply(0, attack)
	modifiers.apply(-1, defense)
	check(modifiers.damage(100, 0, -1) == 150, "Attack buff combines with defense debuff")
	check(modifiers.damage(100, 0, -1, true) == 125, "True damage ignores defense modifiers")
	check(modifiers.damage(100, 0, -2) == 125, "Unselected enemy unaffected")
	modifiers.apply(0, attack)
	check(modifiers.factor(0, "attack") == 1.25, "Reapplication refreshes instead of stacking")
	modifiers.apply(0, effect("debuff", "attack", 25, "enemy"))
	check(modifiers.factor(0, "attack") == 1.0, "Opposite modifiers cancel")
	modifiers.apply(0, effect("buff", "healing", 30, "self"))
	check(modifiers.healing(10, 0) == 13, "Healing power modifier")
	modifiers.end_round()
	check(modifiers.active[0]["buff:attack"].rounds == 2, "Round decremented")
	modifiers.end_round()
	modifiers.apply(0, attack)
	modifiers.end_round()
	check(modifiers.active[0].size() == 1 and modifiers.active[0]["buff:attack"].rounds == 2 and not modifiers.active.has(-1), "Independent expiration and refresh")
	modifiers.clear_actor(0)
	check(modifiers.active.is_empty(), "Actor defeated clears modifiers")

	var loaded := Loader.load_manifest("res://games/demo/game.json")
	check(loaded.ok, "Demo validates")
	if not loaded.ok:
		quit(1)
		return
	var modules: Dictionary = loaded.data.modules
	var roster := Roster.new()
	roster.setup(modules.party)
	roster.select_class(0, "bard")
	var members := roster.snapshot()
	for member in members:
		member.merge({"hp": 1000, "max_hp": 1000, "mp": 500, "level": 50, "row": "front"}, true)
	var foe := {"id":"dummy", "name":"Dummy", "hp":1000, "attack":20, "defense":1}
	var battle := Battle.new()
	battle.setup_group(members, [foe, foe, foe], modules.adventure)
	battle.enemy_health[2] = 0
	var before_mp: int = members[0].mp
	check(battle.act("skill:bard_mastery_5"), "Hybrid attack and enemy group debuff usable")
	check(battle.enemy_health[0] < 1000 and battle.enemy_health[1] == 1000, "Hybrid damages selected enemy only")
	check(is_equal_approx(battle.modifiers.factor(-1, "attack"), 0.85) and is_equal_approx(battle.modifiers.factor(-2, "attack"), 0.85) and battle.modifiers.factor(-3, "attack") == 1.0, "Group debuff hits only living enemies")
	check(members[0].mp == before_mp - 5 and battle.turn == 1, "Hybrid consumes MP and a turn")
	check(battle.last_events.size() == 3 and battle.last_events[1].kind == "modifier", "Modifier events exposed to presentation")
	battle.turn = 0
	members[3].hp = 0
	check(battle.act("skill:bard_skill_4"), "Pure party buff usable even at full HP")
	check(battle.modifiers.factor(0, "attack") == 1.25 and battle.modifiers.factor(1, "attack") == 1.25 and battle.modifiers.factor(3, "attack") == 1.0, "Party buff excludes defeated allies")
	var previous_hp := battle.enemy_hp
	var base_power := 0
	for attr: String in battle.attack_attributes:
		base_power = maxi(base_power, int(members[1].attributes[attr]))
	check(battle.act("attack") and previous_hp - battle.enemy_hp == roundi(maxi(1, base_power - 1) * 1.25), "Buff boosts basic attack")
	check(battle.act("defend"), "Round ends after living allies")
	check(battle.turn == 0 and battle.modifiers.active[0]["buff:attack"].rounds == 2, "Battle expires one round after enemies act")
	battle.modifiers.apply(0, effect("buff", "defense", 25, "self"))
	var hp: int = members[0].hp
	battle._enemy_action(0, 0, 0)
	check(hp - int(members[0].hp) == roundi(20.0 * 0.85 * 0.75), "Enemy damage uses attack and resistance modifiers")
	members[0].hp = 1
	battle._enemy_action(0, 0, 0)
	check(not battle.modifiers.active.has(0), "KO removes party effects")
	battle.setup_group(members, [foe, foe], modules.adventure)
	check(battle.modifiers.active.is_empty(), "New encounter clears all effects")
	var skill: Dictionary = members[0].skills[3]
	var details := SkillDetails.describe(skill, UiSettings.new(), {}, 50)
	check(details.contains("25%") and details.contains("3 rounds"), "Skill details show magnitude and duration")
	var invalid: Dictionary = modules.party.duplicate(true)
	var bad: Dictionary = invalid.classes[0].skills[0].combat
	bad.effects = [{"type": "buff", "target": "enemy", "stat": "attack", "percent": 20}]
	check(not Roster.validate_config(invalid).is_empty(), "Runtime validation rejects incomplete and incompatible modifier")
	print("%d modifier checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
