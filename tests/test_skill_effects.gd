extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const Adventure = preload("res://engine/adventure/adventure_state.gd")
const View = preload("res://engine/adventure/adventure_view.gd")
const Motion = preload("res://engine/presentation/pixel_motion.gd")
const Timeline = preload("res://engine/presentation/battle_animation.gd")
const Atlas = preload("res://engine/presentation/pixel_atlas.gd")

var checks := 0
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failed = true
		printerr("FAIL: ", description)

func _run() -> void:
	var loaded := Loader.load_manifest("res://games/demo/game.json")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	var modules: Dictionary = loaded.data.modules
	var config: Dictionary = modules.adventure
	var roster := Roster.new()
	roster.setup(modules.party)
	var atlas := Atlas.new()
	atlas.setup(config.visuals)
	var motion := Motion.new()
	motion.setup(config.visuals)
	var state := Adventure.new()
	for job: Dictionary in modules.party.classes:
		roster.select_class(0, job.id)
		state.setup(config, roster.snapshot())
		state._start_battle("mire_slime")
		var battle = state.battle
		battle.enemy_hp = 100
		var base_effect := motion.effect_for({"actor":0, "class_id":job.id})
		check(not base_effect.is_empty() and atlas.texture(base_effect.frames[0]) != null, job.id + " basic attack effect")
		var skills: Array[Dictionary] = battle.available_skills()
		check(skills.size() == 1, job.id + " one configured starting skill")
		if skills.is_empty():
			continue
		var skill := skills[0]
		var effect := motion.effect_for({"actor":0,"class_id":job.id,"skill_id":skill.id})
		check(not effect.is_empty() and effect.frames != base_effect.frames and atlas.texture(effect.frames[1]) != null, skill.id + " distinct effect frames")
		var original: int = state.members[1].hp
		state.members[1].hp = 1
		var initial_hp: Array[int] = []
		for member in state.members:
			initial_hp.append(int(member.hp))
		var initial_mp := int(state.members[0].mp)
		var cost := int(skill.combat.mp_cost)
		check(battle.act("skill:" + skill.id), skill.id + " usable")
		check(int(state.members[0].mp) == initial_mp - cost and battle.turn == 1, skill.id + " consumes MP and turn")
		var event: Dictionary = battle.last_events[0]
		check(event.skill_id == skill.id and event.class_id == job.id, "Skill identity in presentation event")
		if skill.combat.kind == "heal":
			check(state.members[1].hp > 1 and state.members[1].hp <= original and battle.enemy_hp == 100, "Heal restores HP, not enemy damage")
		else:
			var expected := maxi(1, int(job.attributes[skill.combat.attribute]) + int(skill.combat.bonus) - int(battle.enemy.defense))
			check(battle.enemy_hp == 100 - expected, skill.id + " configured damage")
		var timeline := Timeline.new()
		timeline.start(initial_hp, 100, battle.last_events, motion)
		var launch: Dictionary = timeline.effect_sample()
		check((launch.is_empty() if effect.mode == "impact" else launch.stage == "launch"), skill.id + " correct launch")
		timeline.advance(0.31 if effect.mode != "impact" else 0.25)
		var impact: Dictionary = timeline.effect_sample()
		check(not impact.is_empty() and impact.stage == "impact" and impact.target == event.target, skill.id + " impact on correct actor")
		check(timeline.enemy_hp == battle.enemy_hp and timeline.hp[1] == int(state.members[1].hp), skill.id + " presentation HP matches result")
		battle.turn = 0
		if skill.combat.kind == "heal":
			state.members[1].hp = 1
		check(battle.act("skill:" + skill.id), skill.id + " second use")
		battle.turn = 0
		state.members[0].mp = cost - 1
		check(not battle.act("skill:" + skill.id) and battle.turn == 0, skill.id + " insufficient MP, no turn consumed")
		battle.setup(state.members, config.enemies[0], config)
		check(int(state.members[0].mp) == cost - 1, skill.id + " MP persists next encounter")
	for enemy: Dictionary in config.enemies:
		var effect := motion.effect_for({"actor":-1,"appearance":enemy.appearance})
		check(not effect.is_empty() and atlas.texture(effect.frames[0]) != null, "Enemy effect " + enemy.id)
	roster.select_class(0,"cleric")
	state.setup(config, roster.snapshot())
	state._start_battle("mire_slime")
	var cleric = state.battle
	check(not cleric.act("skill:heal") and cleric.turn == 0, "Full-health heal refused")
	state.members[1].hp = 0
	check(not cleric.act("skill:heal"), "Heal does not revive")
	state.members[2].hp = int(state.members[2].max_hp) - 1
	check(cleric.act("skill:heal") and state.members[2].hp == state.members[2].max_hp and state.members[1].hp == 0, "Healing caps at max HP and ignores KO")
	cleric.turn = 0
	check(not cleric.act("skill:fireball"), "Cannot use another class's skill")
	var bad: Dictionary = config.visuals.duplicate(true)
	bad.effects.skills.heal = "missing"
	check(not Atlas.validate(bad).is_empty(), "Invalid effect mapping rejected")
	bad = config.visuals.duplicate(true)
	bad.effects.definitions.fx_warrior.frames[0] = "missing"
	check(not Atlas.validate(bad).is_empty(), "Missing effect sprite rejected")
	var view := View.new()
	root.add_child(view)
	roster.select_class(0, "elemental_mage")
	view.setup(config, roster.snapshot())
	view.state._start_battle("mire_slime")
	view._refresh()
	var fireball: Button
	for child in view.panel.get_children():
		if child is Button and child.text.begins_with("Fireball"):
			fireball = child
	check(fireball != null and not fireball.disabled, "Skill button visible")
	if fireball != null:
		fireball.pressed.emit()
		check(view.presentation_battle != null and fireball.disabled, "Skill button starts animation and locks")
		await process_frame
		view._process(2.0)
		check(view.presentation_battle == null, "Skill animation completes")
	print("%d skill and effect checks passed" % checks if not failed else "Skill and effect checks failed")
	quit(1 if failed else 0)
