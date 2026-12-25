extends RefCounted
## Session-local wallet, treatment and merchant operations. No map or UI dependency.

const Currency = preload("res://engine/economy/currency.gd")
const PartyResources = preload("res://engine/party/party_resources.gd")
const ZoneRules = preload("res://engine/adventure/zone_rules.gd")

var gold := 0
var healer: Dictionary = {}
var shop: Dictionary = {}
var shop_member := -1
var shop_pending := false
var message := ""
var members: Array[Dictionary]
var config: Dictionary
var equipment: RefCounted
var catalog: RefCounted

func setup(party: Array[Dictionary], rules: Dictionary, inventory: RefCounted, localization: RefCounted) -> void:
	members = party
	config = rules
	equipment = inventory
	catalog = localization
	gold = int(config.starting_gold)
	healer = {}
	shop = {}
	shop_member = -1
	shop_pending = false
	message = ""

func open_shop(event: Dictionary, zone: int) -> void:
	shop_member = -1
	shop = event.duplicate(true)
	shop.stock = ZoneRules.stock(equipment.catalog, zone, config.get("shop_rules", {}), shop.stock, shop.get("automatic_stock", false))
	shop_pending = true
	message = ""

func open_healer(event: Dictionary) -> void:
	healer = event.duplicate(true)
	message = catalog.text("treatment_cost", [healer.name, int(healer.cost)])

func heal(slot: int) -> bool:
	if healer.is_empty() or slot < 0 or slot >= members.size():
		return false
	var member := members[slot]
	var cost := int(healer.cost)
	if int(member.hp) >= int(member.max_hp) and int(member.get("mp", 0)) >= int(member.get("max_mp", 0)):
		message = catalog.text("healthy")
		return false
	if cost < 0 or gold < cost:
		message = catalog.text("insufficient_gold")
		return false
	gold -= cost
	member.hp = member.max_hp
	if member.has("max_mp"):
		member.mp = member.max_mp
	message = catalog.text("restored", [member.class_name, cost])
	return true

func close_healer() -> void:
	if healer.is_empty():
		return
	healer.clear()
	message = catalog.text("treatment_finished")

func answer_shop(accepted: bool) -> bool:
	if not shop_pending or shop.is_empty() or not healer.is_empty():
		return false
	if accepted:
		shop_pending = false
		message = ""
	else:
		close_shop()
	return true

func select_shop_member(index: int) -> bool:
	if shop_pending or shop.is_empty() or index < 0 or index >= members.size():
		return false
	shop_member = index
	return true

func buy_equipment(id: String, slot: String = "") -> bool:
	if not healer.is_empty() or shop_pending or shop.is_empty() or id not in shop.stock or not equipment.catalog.has(id):
		return false
	var item: Dictionary = equipment.catalog[id]
	if shop_member < 0 or shop_member >= members.size():
		return false
	var member: Dictionary = members[shop_member]
	if int(item.price) < 0 or gold < int(item.price) or member.get("equipment", {}).get(slot, "") == id or not equipment.can_equip(member, slot, id):
		return false
	if not equipment.add(id):
		return false
	if not equipment.equip(member, slot, id):
		equipment.remove(id)
		return false
	PartyResources.refresh_equipment(member, config, equipment)
	gold -= int(item.price)
	message = catalog.text("shop_purchased", [item.name])
	return true

func sell_equipment(id: String) -> bool:
	if not healer.is_empty() or shop_pending or shop.is_empty() or not equipment.catalog.has(id):
		return false
	var price := int(equipment.catalog[id].sell_price)
	if not Currency.can_credit(gold, price) or not equipment.remove(id):
		return false
	gold += price
	message = catalog.text("shop_sold", [equipment.catalog[id].name])
	return true

func credit_reward(amount: int) -> int:
	var credited := Currency.reward_amount(gold, amount)
	gold += credited
	return credited

func close_shop() -> void:
	shop.clear()
	shop_member = -1
	shop_pending = false
	message = catalog.text("shop_left")
