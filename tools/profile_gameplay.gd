extends SceneTree
## Repeatable headless CPU and Godot heap observations; not Android frame profiling.

const Loader = preload("res://engine/content/manifest_loader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const Adventure = preload("res://engine/adventure/adventure_state.gd")
const Battle = preload("res://engine/combat/turn_battle.gd")
const SAMPLES := 5
const NPC_TICKS := 2000
const BATTLES := 200

func _initialize() -> void:
	var loaded := Loader.load_manifest("res://games/demo/game.json")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	var config: Dictionary = loaded.data.modules.adventure
	var roster := Roster.new()
	roster.setup(loaded.data.modules.party)
	var state := Adventure.new()
	state.setup(config, roster.snapshot(), 13)
	var definitions: Array[Dictionary] = []
	for i in 9:
		var enemy: Dictionary = state.enemies["glow_mite"].duplicate(true)
		enemy.hp = 8
		enemy.attack = 1
		definitions.append(enemy)
	var npc_samples: Array[float] = []
	var battle_samples: Array[float] = []
	var heap_before := OS.get_static_memory_usage()
	var total_actions := 0
	for sample in SAMPLES + 1:
		state.setup(config, roster.snapshot(), 13)
		var start := Time.get_ticks_usec()
		for tick in NPC_TICKS:
			state.advance_npcs()
		var npc_ms := (Time.get_ticks_usec() - start) / 1000.0
		start = Time.get_ticks_usec()
		var actions := 0
		for i in BATTLES:
			var battle := Battle.new()
			battle.setup_group(state.members.duplicate(true), definitions, config, state.catalog, state.equipment)
			for action in 200:
				if not battle.outcome.is_empty():
					break
				if not battle.act("attack"):
					printerr("Unexpected benchmark command failure")
					quit(1)
					return
				actions += 1
			if battle.outcome.is_empty():
				printerr("Benchmark battle reached action limit")
				quit(1)
				return
		var battle_ms := (Time.get_ticks_usec() - start) / 1000.0
		if sample > 0:
			npc_samples.append(npc_ms)
			battle_samples.append(battle_ms)
			total_actions += actions
	npc_samples.sort()
	battle_samples.sort()
	print(JSON.stringify({
		"environment": "headless_host",
		"godot": Engine.get_version_info().string,
		"samples": SAMPLES,
		"npc_ticks_per_sample": NPC_TICKS,
		"battles_per_sample": BATTLES,
		"combat_actions": total_actions,
		"npc_median_ms": npc_samples[SAMPLES / 2],
		"combat_median_ms": battle_samples[SAMPLES / 2],
		"godot_static_heap_before_bytes": heap_before,
		"godot_static_heap_after_bytes": OS.get_static_memory_usage()
	}))
	quit(0)
