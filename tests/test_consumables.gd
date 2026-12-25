extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const State = preload("res://engine/adventure/adventure_state.gd")
const SaveStore = preload("res://engine/adventure/save_store.gd")
const View = preload("res://engine/adventure/adventure_view.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)

func _run() -> void:
	var loaded := Loader.load_manifest("res://games/demo/game.json")
	check(loaded.ok, "Demo package validates")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	var modules: Dictionary = loaded.data.modules
	var roster := Roster.new()
	roster.setup(modules.party)
	var state := State.new()
	state.setup(modules.adventure, roster.snapshot())
	check(state.map_id == "starter_village" and state.current_map().portals.all(func(portal): return portal.target_map != "potion_shop"), "No potion store in starting village")
	state.map_id = "village"
	state.player = Vector2i(11, 4)
	check(state.move(Vector2i.UP) and state.map_id == "potion_shop", "City potion shop is reachable")
	check(state.move(Vector2i.UP) and state.move(Vector2i.UP) and state.interact(Vector2i.UP) and state.shop_pending, "Shopkeeper opens dialogue")
	var balance := state.gold
	check(not state.buy_consumable("health_potion") and state.gold == balance, "Pending dialogue blocks purchase")
	check(state.answer_shop(false) and state.shop.is_empty(), "Decline returns to exploration")
	check(state.interact(Vector2i.UP) and state.answer_shop(true) and state.shop.stock.size() == 7, "Accepted dialogue offers seven consumables")
	check(not state.select_shop_member(0), "Consumable purchase needs no member selection")
	check(state.buy_consumable("health_potion") and state.gold == balance - 12 and state.equipment.inventory.health_potion == 1, "Purchase adds shared inventory and deducts gold")
	check(not state.buy_consumable("revival_tonic") and not state.equipment.inventory.has("revival_tonic"), "Insufficient funds blocks purchase")
	check(not state.buy_equipment("health_potion", "main_hand"), "Cannot equip consumables")
	check(not state.use_consumable("health_potion", 0), "Cannot consume during shopping")
	state.gold = 500
	for id in ["greater_health_potion", "mana_potion", "revival_tonic", "antidote", "burn_salve", "bandage"]:
		check(state.buy_consumable(id), "Buy " + id)
	check(state.buy_consumable("health_potion") and state.equipment.inventory.health_potion == 2, "Repeated purchases stack")
	check(state.sell_equipment("health_potion") and state.equipment.inventory.health_potion == 1, "Selling reduces inventory")
	state.close_shop()
	check(state.move(Vector2i.DOWN) and state.move(Vector2i.DOWN) and state.move(Vector2i.DOWN) and state.map_id == "village", "Potion shop exits to city")
	check(not state.equipment.can_equip(state.members[0], "main_hand", "health_potion"), "Consumable cannot occupy equipment slot")
	check(not state.use_consumable("health_potion", 0) and state.equipment.inventory.health_potion == 1, "Full-health use does not waste potion")
	state.members[0].hp = int(state.members[0].max_hp) - 5
	check(state.use_consumable("health_potion", 0) and state.members[0].hp == state.members[0].max_hp and not state.equipment.inventory.has("health_potion"), "Healing caps at missing HP and removes one item")
	state.members[1].mp = 0
	check(state.use_consumable("mana_potion", 1) and state.members[1].mp == mini(20, int(state.members[1].max_mp)), "MP potion restores mana")
	state.members[1].hp = 0
	check(state.use_consumable("revival_tonic", 1) and state.members[1].hp == mini(20, int(state.members[1].max_hp)), "Revive restores defeated member")
	check(not state.use_consumable("antidote", 0), "No active condition outside battle")
	var snapshot := SaveStore.snapshot(loaded.data.id, state)
	var restored := SaveStore.restore(snapshot, loaded.data)
	check(not restored.is_empty() and restored.state.equipment.inventory.get("antidote") == 1, "Consumables survive save/load")
	state.map_id = "equipment_shop"
	state.player = Vector2i(3, 3)
	check(state.interact(Vector2i.UP) and state.answer_shop(true) and "antidote" not in state.shop.stock, "Equipment shop cannot stock potions")
	check(not state.sell_equipment("antidote") and not state.buy_consumable("antidote"), "Equipment shop rejects potion transactions")
	state.close_shop()
	state._start_battle("mire_slime")
	var battle = state.battle
	battle.modifiers.apply_periodic(1, "poison", 5, 3)
	battle.modifiers.apply_periodic(1, "burn", 5, 3)
	battle.modifiers.apply_periodic(1, "bleeding", 5, 3)
	check(not battle.act("item:antidote:0") and battle.turn == 0, "Wrong target does not consume item or turn")
	check(state.combat_action("item:antidote:1") and battle.turn == 1 and not battle.modifiers.has_condition(1, "poison") and battle.modifiers.has_condition(1, "burn"), "Antidote removes only poison, consumes turn")
	check(state.combat_action("item:burn_salve:1") and not battle.modifiers.has_condition(1, "burn"), "Salve removes burn")
	check(state.combat_action("item:bandage:1") and not battle.modifiers.has_condition(1, "bleeding"), "Bandage removes bleeding")
	state.members[0].hp = 1
	check(state.combat_action("item:greater_health_potion:0") and int(state.members[0].hp) > 1, "Potion works in combat")
	check(state.equipment.inventory.is_empty(), "Consumed items removed from inventory")

	# Live UI path, including a real popup submenu target.
	var view := View.new()
	root.add_child(view)
	view.setup(modules.adventure, roster.snapshot())
	view.state.map_id = "potion_shop"
	view.state.player = Vector2i(3, 3)
	view.state.gold = 100
	view.state.interact(Vector2i.UP)
	view.state.answer_shop(true)
	view._refresh()
	var buy := _find_button(view.panel, "Buy - 12 G")
	check(buy != null and not buy.disabled, "Potion store buy button rendered")
	if buy != null:
		buy.pressed.emit()
	check(view.state.equipment.inventory.get("health_potion", 0) == 1, "Buy button updates inventory")
	view._shop_action("leave", "")
	view._open_character(0)
	view._equipment_action("page", "", "items")
	view.state.members[0].hp = 1
	view._refresh()
	var use := _find_button(view.panel, "Use")
	check(use != null and not use.disabled, "Character items page offers target-specific use")
	if use != null:
		use.pressed.emit()
	check(not view.state.equipment.inventory.has("health_potion"), "Exploration use button consumes item")
	view._close_menu()
	view.state.equipment.add("antidote")
	view.state._start_battle("mire_slime")
	view.state.battle.modifiers.apply_periodic(1, "poison", 3, 3)
	view._refresh()
	var menu := _find_button(view.panel, "Items") as MenuButton
	check(menu != null and menu.get_popup().item_count == 1, "Battle inventory popup rendered")
	if menu != null:
		var submenu := menu.get_popup().get_node("Targets_antidote") as PopupMenu
		check(submenu != null and submenu.is_item_disabled(0) and not submenu.is_item_disabled(1), "Target submenu enables poisoned ally only")
		submenu.id_pressed.emit(submenu.get_item_id(1))
	check(not view.state.equipment.inventory.has("antidote") and not view.state.battle.modifiers.has_condition(1, "poison"), "Battle menu cures selected ally")
	view.queue_free()
	await process_frame
	print("%d consumable and potion shop checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _find_button(node: Node, title: String) -> Button:
	if node is Button and node.text == title:
		return node
	for child in node.get_children():
		var result := _find_button(child, title)
		if result != null:
			return result
	return null
