extends RefCounted
## Shared inventory and equipment operations. No game-specific class IDs.

const SLOTS = ["main_hand", "off_hand", "head", "body", "accessory_1", "accessory_2"]
const MAX_QUANTITY = 2147483647
var catalog: Dictionary = {}
var inventory: Dictionary = {}

func setup(items: Array) -> bool:
	var index: Dictionary = {}
	for item: Dictionary in items:
		if index.has(item.id):
			return false
		index[item.id] = item.duplicate(true)
	catalog = index
	inventory.clear()
	return true

func add(id: String, quantity: int = 1) -> bool:
	var current := int(inventory.get(id, 0))
	if not catalog.has(id) or quantity <= 0 or current < 0 or quantity > MAX_QUANTITY - current:
		return false
	inventory[id] = current + quantity
	return true

func remove(id: String, quantity: int = 1) -> bool:
	var current := int(inventory.get(id, 0))
	if not catalog.has(id) or quantity <= 0 or current < quantity:
		return false
	if current == quantity:
		inventory.erase(id)
	else:
		inventory[id] = current - quantity
	return true

func can_equip(member: Dictionary, slot: String, id: String) -> bool:
	if slot not in SLOTS or not catalog.has(id):
		return false
	var item: Dictionary = catalog[id]
	if item.get("type", "") == "consumable":
		return false
	if member.class_id not in item.allowed_classes or int(member.get("level", 1)) < int(item.required_level):
		return false
	if item.slot != slot and not (item.slot == "accessory" and slot in ["accessory_1", "accessory_2"]):
		return false
	var equipped: Dictionary = member.get("equipment", {})
	if slot == "off_hand" and equipped.has("main_hand") and int(catalog[equipped.main_hand].hands) == 2:
		return false
	if slot == "main_hand" and int(item.hands) == 2 and equipped.has("off_hand"):
		return false
	for attribute: String in item.modifiers:
		if attribute != "max_mp" and not member.attributes.has(attribute):
			return false
	return true

func equip(member: Dictionary, slot: String, id: String) -> bool:
	if not can_equip(member, slot, id) or int(inventory.get(id, 0)) <= 0:
		return false
	var equipped: Dictionary = member.get("equipment", {})
	var previous: String = equipped.get(slot, "")
	if previous == id:
		return true
	if not previous.is_empty() and not add(previous):
		return false
	if not remove(id):
		if not previous.is_empty():
			remove(previous)
		return false
	equipped[slot] = id
	member.equipment = equipped
	return true

func unequip(member: Dictionary, slot: String) -> bool:
	var equipped: Dictionary = member.get("equipment", {})
	if slot not in SLOTS or not equipped.has(slot):
		return false
	if not add(equipped[slot]):
		return false
	equipped.erase(slot)
	return true

func modifiers(member: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for id: String in member.get("equipment", {}).values():
		if not catalog.has(id):
			continue
		for attribute: String in catalog[id].modifiers:
			result[attribute] = int(result.get(attribute, 0)) + int(catalog[id].modifiers[attribute])
	return result

func effective_attributes(member: Dictionary) -> Dictionary:
	var result: Dictionary = member.attributes.duplicate(true)
	var bonuses := modifiers(member)
	for attribute: String in result:
		result[attribute] = maxi(0, int(result[attribute]) + int(bonuses.get(attribute, 0)))
	return result

func comparison(member: Dictionary, slot: String, id: String) -> Dictionary:
	if not catalog.has(id) or catalog[id].get("type", "") == "consumable":
		return {}
	var current: Dictionary = catalog.get(member.get("equipment", {}).get(slot, ""), {})
	var old: Dictionary = current.get("modifiers", {})
	var next: Dictionary = catalog[id].modifiers
	var delta: Dictionary = {}
	for attribute: String in old:
		delta[attribute] = -int(old[attribute])
	for attribute: String in next:
		delta[attribute] = int(delta.get(attribute, 0)) + int(next[attribute])
	return {"current": current, "delta": delta, "compatible": can_equip(member, slot, id)}
