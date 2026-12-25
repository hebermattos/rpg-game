extends RefCounted
## Default deterministic, formation-weighted enemy target policy.
## Combat owns damage, shields and the lifecycle; this policy only selects targets.

var cursor := 0

func reset() -> void:
	cursor = 0

func next_target(targets: Array[int]) -> int:
	if targets.is_empty():
		return -1
	var index := targets[cursor % targets.size()]
	cursor += 1
	return index

func weighted_targets(members: Array[Dictionary], formation: Dictionary) -> Array[int]:
	var targets: Array[int] = []
	for i in members.size():
		if int(members[i].hp) > 0:
			var weight := int(formation.get("front_target_weight", 1)) if members[i].get("row", "front") == "front" else 1
			for repeat in weight:
				targets.append(i)
	return targets
