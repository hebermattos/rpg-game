extends RefCounted
## Composable effects for the current combat model (enemy effects use the selected target).

static func targets(effect: Dictionary, members: Array[Dictionary], actor: int) -> Array[int]:
	var result: Array[int] = []
	match effect.target:
		"enemy":
			result.append(-1)
		"self":
			result.append(actor)
		"all_allies":
			for i in members.size():
				if int(members[i].hp) > 0:
					result.append(i)
		"defeated_ally":
			for i in members.size():
				if int(members[i].hp) == 0:
					result.append(i)
					break
		"lowest_hp_ally":
			var lowest := 1.0
			var slot := -1
			for i in members.size():
				var ratio := float(members[i].hp) / maxf(1.0, float(members[i].max_hp))
				if ratio > 0.0 and ratio < lowest:
					lowest = ratio
					slot = i
			if slot >= 0:
				result.append(slot)
	return result

static func power(effect: Dictionary, member: Dictionary) -> int:
	return maxi(1, int(round((int(member.attributes[effect.attribute]) + int(effect.bonus)) * float(effect.get("multiplier", 1.0)))))
