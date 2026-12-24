extends RefCounted
## Plays combat events in order, with independent presentation-only HP snapshots.
## Actor -1 represents the enemy; nonnegative actors are party slots.

var motion: RefCounted
var phases: Array[Dictionary] = []
var elapsed := 0.0
var hp: Array[int] = []
var enemy_hp := 0

func start(player_hp: Array[int], initial_enemy_hp: int, events: Array[Dictionary], animation: RefCounted) -> void:
	motion = animation
	hp = player_hp.duplicate()
	enemy_hp = initial_enemy_hp
	phases.clear()
	elapsed = 0.0
	for event in events:
		match event.kind:
			"attack":
				phases.append({"clip": "attack", "actor": event.actor})
				phases.append({"clip": "hit", "actor": event.target, "hp": event.hp})
				if event.hp == 0:
					phases.append({"clip": "defeat", "actor": event.target})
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
		if phase.actor == -1:
			enemy_hp = phase.hp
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
