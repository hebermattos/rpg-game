extends RefCounted
## Session-local wallet, treatment and merchant operations. No map or UI dependency.

const Consumables = preload("res://engine/party/consumables.gd")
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
	var stock_catalog: Dictionary = {}
	var consumable_shop: bool = shop.get("kind", "equipment") == "consumables"
	for id: String in equipment.catalog:
		if Consumables.is_consumable(equipment.catalog[id]) == consumable_shop:
			stock_catalog[id] = equipment.catalog[id]
	if consumable_shop:
		shop.stock = stock_catalog.keys() if shop.get("automatic_stock", false) else shop.stock.filter(func(id): return stock_catalog.has(id))
	else:
		shop.stock = ZoneRules.stock(stock_catalog, zone, config.get("shop_rules", {}), shop.stock, shop.get("automatic_stock", false))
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
	if shop_pending or shop.is_empty() or shop.get("kind", "equipment") != "equipment" or index < 0 or index >= members.size():
		return false
	shop_member = index
	return true

func buy_equipment(id: String, slot: String = "") -> bool:
	if not healer.is_empty() or shop_pending or shop.is_empty() or shop.get("kind", "equipment") != "equipment" or id not in shop.stock or not equipment.catalog.has(id):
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

func buy_consumable(id: String) -> bool:
	if not healer.is_empty() or shop_pending or shop.is_empty() or shop.get("kind", "equipment") != "consumables" or id not in shop.stock:
		return false
	var item: Dictionary = equipment.catalog.get(id, {})
	if not Consumables.is_consumable(item) or int(item.price) < 1 or gold < int(item.price) or not equipment.add(id):
		return false
	gold -= int(item.price)
	message = catalog.text("shop_purchased", [item.name])
	return true

func sell_equipment(id: String) -> bool:
	if not healer.is_empty() or shop_pending or shop.is_empty() or not equipment.catalog.has(id):
		return false
	if Consumables.is_consumable(equipment.catalog[id]) != (shop.get("kind", "equipment") == "consumables"):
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
