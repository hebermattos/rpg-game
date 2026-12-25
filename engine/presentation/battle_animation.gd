extends RefCounted
## Plays combat events in order, with independent presentation-only HP snapshots.
## Negative actor IDs encode enemy slots (-1 through -9); nonnegative IDs are party slots.

var motion: RefCounted
var phases: Array[Dictionary] = []
var elapsed := 0.0
var hp: Array[int] = []
var enemy_health: Array[int] = []
var enemy_hp: int:
	get: return enemy_health[0] if not enemy_health.is_empty() else 0

func start(player_hp: Array[int], initial_enemy_hp: int, events: Array[Dictionary], animation: RefCounted) -> void:
	start_group(player_hp, [initial_enemy_hp], events, animation)

func start_group(player_hp: Array[int], initial_enemy_health: Array[int], events: Array[Dictionary], animation: RefCounted) -> void:
	motion = animation
	hp = player_hp.duplicate()
	enemy_health = initial_enemy_health.duplicate()
	phases.clear()
	elapsed = 0.0
	for event in events:
		match event.kind:
			"attack", "heal":
				var effect: Dictionary = motion.effect_for(event)
				var casting: bool = event.kind == "heal" or effect.get("mode", "impact") != "impact"
				var launch := "cast" if casting and motion.duration("cast") > 0.0 else "attack"
				phases.append({"clip": launch, "actor": event.actor, "source": event.actor, "target": event.target, "effect": effect, "stage": "launch"})
				var impact := "heal" if event.kind == "heal" else "hit"
				phases.append({"clip": impact, "actor": event.target, "hp": event.hp, "source": event.actor, "target": event.target, "effect": effect, "stage": "impact"})
				if event.hp == 0 and event.kind == "attack":
					phases.append({"clip": "defeat", "actor": event.target})
			"item_use":
				phases.append({"clip": "heal", "actor": event.target})
			"periodic_damage":
				# No attack launch: damage belongs to an already active condition.
				phases.append({"clip": "hit", "actor": event.target, "hp": event.hp})
				if event.hp == 0:
					phases.append({"clip": "defeat", "actor": event.target})
			"modifier":
				var effect: Dictionary = motion.effect_for(event)
				var launch := "cast" if motion.duration("cast") > 0.0 else "attack"
				phases.append({"clip": launch, "actor": event.actor, "source": event.actor, "target": event.target, "effect": effect, "stage": "launch"})
				phases.append({"clip": "heal", "actor": event.target, "source": event.actor, "target": event.target, "effect": effect, "stage": "impact"})
			"defend":
				phases.append({"clip": "defend", "actor": event.actor})
	_enter_phase()
	advance(0.0)

func active() -> bool:
	return not phases.is_empty()

func _enter_phase() -> void:
	if not active():
		return
	var phase := phases[0]
	if phase.has("hp"):
		phase["delta"] = int(phase.hp) - (enemy_health[-1 - phase.actor] if phase.actor < 0 else hp[phase.actor])
		if phase.actor < 0:
			enemy_health[-1 - phase.actor] = phase.hp
		else:
			hp[phase.actor] = phase.hp

func advance(delta: float) -> void:
	elapsed += maxf(delta, 0.0)
	while active():
		var length: float = motion.duration(phases[0].clip)
		if elapsed < length:
			break
		elapsed -= length
		phases.pop_front()
		_enter_phase()

func actor_pose(actor: int) -> Dictionary:
	if active() and phases[0].actor == actor:
		var clip: String = phases[0].clip
		return motion.pose(clip, elapsed / maxf(motion.duration(clip), 0.001))
	return {}

func actor_is_animating(actor: int) -> bool:
	return active() and phases[0].actor == actor


## Returns a render-only effect sample; no effect or a melee launch draws nothing.
func effect_sample() -> Dictionary:
	if not active():
		return {}
	var phase := phases[0]
	var effect: Dictionary = phase.get("effect", {})
	if effect.is_empty() or (phase.stage == "launch" and effect.mode == "impact"):
		return {}
	var progress := clampf(elapsed / maxf(motion.duration(phase.clip), 0.001), 0.0, 1.0)
	var frames: Array = effect.frames
	return {"source": phase.source, "target": phase.target, "stage": phase.stage,
		"mode": effect.mode, "size": int(effect.size), "progress": progress,
		"frame": frames[mini(int(progress * frames.size()), frames.size() - 1)]}


func feedback_sample() -> Dictionary:
	if not active() or not phases[0].has("delta"):
		return {}
	var phase := phases[0]
	return {"actor": phase.actor, "delta": phase.delta,
		"progress": clampf(elapsed / maxf(motion.duration(phase.clip), 0.001), 0.0, 1.0)}
