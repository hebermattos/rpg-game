extends RefCounted
## Shared, data-driven one-use items. The caller supplies encounter conditions only in battle.

static func is_consumable(item: Dictionary) -> bool:
	return item.get("type", "") == "consumable"

static func can_use(item: Dictionary, member: Dictionary, conditions: RefCounted = null, target: int = -1) -> bool:
	if not is_consumable(item):
		return false
	var effect: Dictionary = item.effect
	if effect.type == "revive":
		return int(member.hp) == 0
	if int(member.hp) <= 0:
		return false
	match effect.type:
		"heal":
			return int(member.hp) < int(member.max_hp)
		"restore_mp":
			return member.has("mp") and int(member.mp) < int(member.max_mp)
		"cleanse":
			return conditions != null and conditions.has_condition(target, effect.condition)
	return false

## No item is lost on an invalid target, ineffective action or empty inventory.
static func use(inventory: RefCounted, id: String, member: Dictionary, conditions: RefCounted = null, target: int = -1) -> Dictionary:
	var item: Dictionary = inventory.catalog.get(id, {})
	if not can_use(item, member, conditions, target) or not inventory.remove(id):
		return {}
	var effect: Dictionary = item.effect
	var amount := 0
	match effect.type:
		"heal", "revive":
			amount = mini(int(member.max_hp) - int(member.hp), int(effect.amount))
			member.hp = int(member.hp) + amount
		"restore_mp":
			amount = mini(int(member.max_mp) - int(member.mp), int(effect.amount))
			member.mp = int(member.mp) + amount
		"cleanse":
			conditions.clear_condition(target, effect.condition)
	return {"type": effect.type, "name": item.name, "amount": amount, "condition": effect.get("condition", "")}
