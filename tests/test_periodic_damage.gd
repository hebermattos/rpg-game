extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const Adventure = preload("res://engine/adventure/adventure_state.gd")
const Battle = preload("res://engine/combat/turn_battle.gd")
const Modifiers = preload("res://engine/combat/battle_modifiers.gd")
const Motion = preload("res://engine/presentation/pixel_motion.gd")
const Timeline = preload("res://engine/presentation/battle_animation.gd")
const Details = preload("res://engine/presentation/skill_details.gd")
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

func _run() -> void:
	var loaded := Loader.load_manifest("res://games/demo/game.json")
	check(loaded.ok, "Demo validates")
	if not loaded.ok:
		quit(1)
		return
	var modules: Dictionary = loaded.data.modules
	var roster := Roster.new()
	roster.setup(modules.party)
	roster.select_class(0, "rogue")
	var party := roster.snapshot()
	for member in party:
		member.merge({"hp": 1000, "max_hp": 1000, "mp": 500, "level": 50, "row": "front"}, true)
	var dummy := {"id": "dummy", "name": "Dummy", "hp": 1000, "attack": 1, "defense": 0}
	var battle := Battle.new()
	battle.setup_group(party, [dummy, dummy], modules.adventure)
	battle.select_enemy(1)
	var skill: Dictionary = party[0].skills[1]
	var mp: int = party[0].mp
	check(battle.act("skill:" + skill.id), "Poison skill usable")
	check(party[0].mp == mp - int(skill.combat.mp_cost) and battle.turn == 1, "Poison skill consumes MP and turn")
	check(not battle.modifiers.periodic.has(-1) and battle.modifiers.periodic.has(-2), "Poison only targets selected living enemy")
	var power: int = battle.modifiers.periodic[-2].poison.damage
	var hp: int = battle.enemy_health[1]
	check(power > 0 and battle.modifiers.periodic[-2].poison.rounds == 3 and hp < 1000, "Hybrid ability applies direct and periodic damage")
	check(battle.act("defend") and battle.act("defend") and battle.act("defend"), "End initial round")
	check(battle.enemy_health[1] == hp - power and battle.enemy_health[0] == 1000, "First tick at round end")
	check(battle.modifiers.periodic[-2].poison.rounds == 2, "Timer decremented after tick")
	var event: Dictionary = battle.last_events.back()
	check(event.kind == "periodic_damage" and event.target == -2 and event.hp == hp - power, "Correct target and HP in periodic event")
	var motion := Motion.new()
	motion.setup(modules.adventure.visuals)
	var timeline := Timeline.new()
	timeline.start_group([1000, 1000, 1000, 1000], [1000, hp], [event], motion)
	check(timeline.enemy_health[1] == hp - power and timeline.enemy_health[0] == 1000 and timeline.feedback_sample().delta == -power, "Periodic animation updates HP without attack launch")
	check(timeline.phases.size() == 1 and timeline.phases[0].clip == "hit", "One hit phase for periodic damage")
	for round_index in 2:
		for i in party.size():
			check(battle.act("defend"), "Pass round")
	check(battle.enemy_health[1] == hp - power * 3 and battle.modifiers.periodic.is_empty(), "Exactly three ticks and expiration")
	var active := Modifiers.new()
	active.apply_periodic(-1, "poison", 5, 3)
	active.end_round()
	active.apply_periodic(-1, "poison", 7, 3)
	active.apply_periodic(-1, "burn", 4, 2)
	check(active.periodic_ticks().size() == 2 and active.periodic[-1].poison.damage == 7 and active.periodic[-1].poison.rounds == 3, "Same condition refreshes; distinct conditions coexist")
	active.clear_actor(-1)
	check(active.periodic.is_empty(), "KO clears periodic conditions")

	# A package can configure a standalone group condition without a direct hit.
	var group_skill := {"id": "group_condition", "name": "Group condition", "combat": {
		"kind": "damage_over_time", "attribute": "agility", "bonus": 1, "uses": 2,
		"effects": [{"type": "damage_over_time", "condition": "custom_condition", "attribute": "agility", "bonus": 1, "target": "all_enemies", "rounds": 2}]}}
	party[0].skills.append(group_skill)
	battle.setup_group(party, [dummy, dummy, dummy], modules.adventure)
	battle.enemy_health[2] = 0
	check(battle.act("skill:group_condition"), "Standalone group periodic skill usable")
	check(battle.enemy_health == [1000, 1000, 0] and battle.modifiers.periodic.has(-1) and battle.modifiers.periodic.has(-2) and not battle.modifiers.periodic.has(-3), "Group condition targets living enemies without immediate damage")
	check(battle.modifiers.summary(-1, battle.catalog).contains("CUS:2"), "Generic condition status indicator includes remaining rounds")
	party[0].skills.pop_back()

	# Enemy attacks can apply data-driven poison, but fully absorbed hits cannot.
	var venomous := dummy.duplicate()
	venomous.attack = 20
	venomous.on_hit_damage_over_time = {"condition": "poison", "attack_percent": 20, "rounds": 2}
	battle.setup(party, venomous, modules.adventure)
	battle.shields[0] = 30
	var before: int = party[0].hp
	battle._enemy_action(0, 0, 0)
	check(party[0].hp == before and battle.modifiers.periodic.is_empty(), "Full absorption prevents on-hit poison")
	battle._enemy_action(0, 0, 0)
	check(battle.modifiers.periodic[0].poison.damage == 4 and battle.modifiers.periodic[0].poison.rounds == 2, "Enemy poison uses configured attack percentage")
	battle.shields[0] = 50
	battle.defended[0] = true
	before = int(party[0].hp)
	battle._tick_periodic()
	check(party[0].hp == before - 4 and battle.shields[0] == 50, "Periodic damage bypasses defense and shields")
	party[0].hp = 1
	battle._tick_periodic()
	check(party[0].hp == 0 and not battle.modifiers.periodic.has(0), "Periodic damage can KO a party member and clears state")
	battle.setup(party, dummy, modules.adventure)
	check(battle.modifiers.periodic.is_empty(), "New encounter clears conditions")

	# Lethal enemy ticks retarget surviving enemy slots.
	battle.setup_group(party, [dummy, dummy], modules.adventure)
	battle.modifiers.apply_periodic(-1, "poison", 5000, 1)
	battle._enemy_turn()
	check(battle.enemy_health[0] == 0 and battle.selected_enemy == 1 and battle.outcome.is_empty(), "Periodic KO selects a living enemy")
	battle.modifiers.apply_periodic(-2, "burn", 5000, 1)
	battle._enemy_turn()
	check(battle.outcome == "victory" and battle.enemy_health[1] == 0, "Periodic KO completes the battle")
	# Party loses if both sides are defeated by the same round's damage.
	party[1].hp = 3
	party[2].hp = 0
	party[3].hp = 0
	battle.setup(party, dummy, modules.adventure)
	battle.modifiers.apply_periodic(1, "poison", 5000, 1)
	battle.modifiers.apply_periodic(-1, "poison", 5000, 1)
	battle._enemy_turn()
	check(battle.outcome == "defeat" and battle.enemy_hp == 0, "Simultaneous periodic KO resolves as defeat")

	var state := Adventure.new()
	state.setup(modules.adventure, roster.snapshot())
	state._start_battle("mire_slime")
	var starting_gold := state.gold
	state.battle.modifiers.apply_periodic(-1, "poison", 99999, 1)
	for member in state.members:
		member.hp = int(member.max_hp)
	for i in state.members.size():
		if state.battle != null:
			check(state.combat_action("defend"), "Adventure action")
	check(state.battle == null and not state.game_over and state.gold > starting_gold, "Periodic victory returns to exploration and grants reward")

	var details := Details.describe(skill, UiSettings.new(), {}, 50)
	check(details.contains("Poison") and details.contains("3 rounds"), "Localized skill detail shows condition and duration")
	var invalid: Dictionary = modules.party.duplicate(true)
	invalid.classes[0].skills[0].combat.effects = [{"type": "damage_over_time", "target": "self", "attribute": "strength", "bonus": 1, "rounds": 3}]
	check(not Roster.validate_config(invalid).is_empty(), "Missing condition and invalid target rejected")
	print("%d periodic damage checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
