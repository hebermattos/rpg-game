extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const View = preload("res://engine/adventure/adventure_view.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var data := Loader.load_manifest("res://games/demo/game.json")
	if not data.ok:
		quit(1)
		return
	var roster := Roster.new()
	roster.setup(data.data.modules.party)
	var view := View.new()
	root.add_child(view)
	var config: Dictionary = data.data.modules.adventure.duplicate(true)
	config.start_map = "village" # Exercise the existing district and outskirts route.
	config.maps[0].edge_exit = {"target_map": "outskirts", "target_x": 6, "target_y": 2}
	config.maps[2].random_encounters.chance_percent = 100
	config.maps[2].random_encounters.pool = [{"enemy": "mire_slime", "weight": 1}]
	view.setup(config, roster.snapshot())
	var right := _find_button(view.controls, "→")
	if right == null:
		quit(1)
		return
	right.pressed.emit()
	if view.state.player != Vector2i(5, 5):
		printerr("Touch movement adapter failed")
		quit(1)
		return
	for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.RIGHT,
		Vector2i.RIGHT, Vector2i.DOWN, Vector2i.DOWN, Vector2i.DOWN]:
		view._move(direction)
	var attack := _find_button(view.panel, "Attack")
	if attack == null or view.controls.visible:
		printerr("Battle UI not visible")
		quit(1)
		return
	attack.pressed.emit()
	if view.state.battle == null or view.state.battle.turn != 1:
		printerr("Attack button failed")
		quit(1)
		return
	if view.presentation_battle == null or not attack.disabled:
		printerr("Combat animation did not lock controls")
		quit(1)
		return
	attack.pressed.emit()
	if view.state.battle.turn != 1:
		printerr("Repeated attack bypassed animation lock")
		quit(1)
		return
	view._process(5.0)
	var actions := 0
	while view.state.battle != null and actions < 20:
		_find_button(view.panel, "Attack").pressed.emit()
		if view.state.battle == null and view.presentation_battle == null:
			printerr("Victory skipped the defeat animation")
			quit(1)
			return
		view._process(5.0)
		actions += 1
	if view.state.battle != null or not view.controls.visible:
		printerr("Battle did not return to exploration")
		quit(1)
		return
	view.state.current_map().random_encounters.chance_percent = 0
	for direction: Vector2i in [Vector2i.UP, Vector2i.UP, Vector2i.LEFT, Vector2i.LEFT, Vector2i.LEFT, Vector2i.UP, Vector2i.UP,
		Vector2i.LEFT, Vector2i.LEFT, Vector2i.LEFT, Vector2i.UP, Vector2i.UP, Vector2i.UP, Vector2i.UP, Vector2i.UP, Vector2i.UP]:
		view._move(direction)
	if not view.state.healer.is_empty():
		printerr("Movement must not open treatment")
		quit(1)
		return
	view.overlay_buttons.action.pressed.emit()
	if view.state.healer.is_empty() or view.panel == null or view.panel.dialogue == null or not view.map_canvas.visible or view.status.visible:
		printerr("Treatment UI not visible")
		quit(1)
		return
	await process_frame
	await process_frame
	var bubble: Control = view.panel.dialogue
	if bubble.position + bubble.size * 0.5 != Vector2(320, 180) or not Rect2(Vector2.ZERO, Vector2(640, 360)).encloses(Rect2(bubble.position, bubble.size)):
		printerr("Treatment bubble must remain centered after container layout")
		quit(1)
		return
	var treat := _find_button(view.panel, "Treat Warrior", false)
	if treat == null:
		quit(1)
		return
	var gold_before := view.state.gold
	var treatment_cost := int(view.state.healer.cost)
	treat.pressed.emit()
	if view.state.gold != gold_before - treatment_cost or view.state.members[0].hp != view.state.members[0].max_hp:
		printerr("Treatment button failed")
		quit(1)
		return
	_find_button(view.panel, "Leave clinic").pressed.emit()
	if not view.state.healer.is_empty() or not view.controls.visible:
		printerr("Treatment did not return to exploration")
		quit(1)
		return
	if not _check_shop_dialogue(view) or not _check_equipment_details(view):
		quit(1)
		return
	print("Merchant dialogue and adventure UI checks passed")
	quit(0)

func _find_button(node: Node, title: String, exact: bool = true) -> Button:
	if node == null:
		return null
	if node is Button and (node.text == title if exact else node.text.begins_with(title)):
		return node
	for child in node.get_children():
		var found := _find_button(child, title, exact)
		if found != null:
			return found
	return null

func _check_shop_dialogue(view: Control) -> bool:
	var state = view.state
	state.map_id = "equipment_shop"
	state.player = Vector2i(3, 3)
	view.map_canvas.invalidate()
	view._refresh()
	var gold: int = state.gold
	state.equipment.add("shortbow")
	var inventory: Dictionary = state.equipment.inventory.duplicate(true)
	view._move(Vector2i.UP)
	if state.shop_pending or state.player != Vector2i(3, 3):
		printerr("Movement must not start a merchant conversation")
		return false
	view.overlay_buttons.action.pressed.emit()
	var yes := _find_button(view.panel, "Yes")
	var no := _find_button(view.panel, "No")
	if not state.shop_pending or yes == null or no == null or view.controls.visible or not view.map_canvas.visible or view.panel.dialogue == null or view.status.visible or not _has_label(view.panel, "Hello, travelers! Welcome. Would you like to buy something?"):
		printerr("Merchant must greet and offer Yes/No before presenting stock")
		return false
	if state.player != Vector2i(3, 3) or state.move(Vector2i.DOWN) or state.can_manage_equipment() or state.select_shop_member(0) or state.buy_equipment("iron_sword", "main_hand") or state.sell_equipment("shortbow"):
		printerr("Pending dialogue must block movement, equipment and transactions")
		return false
	# Random keys and clicks outside the choices must not answer the merchant.
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	view.get_viewport().push_input(key)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = Vector2(2, 2)
	click.pressed = true
	view.get_viewport().push_input(click)
	click = click.duplicate()
	click.pressed = false
	view.get_viewport().push_input(click)
	if not state.shop_pending or yes.focus_mode != Control.FOCUS_ALL or no.focus_mode != Control.FOCUS_ALL:
		printerr("Merchant requires an explicit choice; choices must support keyboard focus")
		return false
	no.pressed.emit()
	if not state.shop.is_empty() or state.shop_pending or not view.controls.visible or state.player != Vector2i(3, 3) or state.gold != gold or state.equipment.inventory != inventory:
		printerr("Declining a shop must return to exploration without changes")
		return false
	view.overlay_buttons.action.pressed.emit()
	yes = _find_button(view.panel, "Yes")
	if not state.shop_pending or yes == null:
		printerr("Returning to the merchant must reopen the greeting")
		return false
	# Explicit keyboard focus plus confirmation is equivalent to tapping Yes.
	yes.grab_focus()
	var confirm := InputEventKey.new()
	confirm.keycode = KEY_ENTER
	confirm.pressed = true
	view.get_viewport().push_input(confirm)
	confirm = confirm.duplicate()
	confirm.pressed = false
	view.get_viewport().push_input(confirm)
	if state.shop_pending or state.shop.is_empty() or view.controls.visible or _find_button(view.panel, "Leave shop") == null or _find_button(view.panel, "Sell Shortbow - 50 G") == null:
		printerr("Accepting must open existing buy/sell UI")
		return false
	_find_button(view.panel, "Leave shop").pressed.emit()
	state.equipment.remove("shortbow")
	return state.shop.is_empty() and not state.shop_pending and view.controls.visible

func _check_equipment_details(view: Control) -> bool:
	var state = view.state
	state.equipment.add("shortbow", 2)
	state.equipment.add("iron_sword")
	state.shop = {"name": "Test shop", "stock": ["iron_sword", "shortbow"]}
	state.shop_member = -1
	view._refresh()
	var sword_details := "Weapon / Sword | Rarity: Common\nSlot: Main Hand | Required level: 1\nClasses: Warrior, Paladin\nHands: 1 | Basic attack: Melee\nModifiers: Strength +3\nBuy: 100 G | Sell: 50 G"
	var bow_details := "Weapon / Bow | Rarity: Common\nSlot: Main Hand | Required level: 1\nClasses: Archer\nHands: 2 | Basic attack: Ranged\nModifiers: Strength +3, Agility +2\nBuy: 100 G | Sell: 50 G"
	if not _has_label(view.panel, sword_details) or _find_button(view.panel, "Buy and equip", false) != null:
		printerr("Shop must disclose weapon details but require member selection for buying")
		return false
	view._shop_action("select_member", "0")
	if not _has_label(view.panel, sword_details) or not _has_label(view.panel, "Strength: 0 -> 3 (+3)"):
		printerr("Shop must disclose weapon modifiers and the comparison")
		return false
	if not _has_label(view.panel, bow_details) or not _find_button(view.panel, "Incompatible (class, level or slot)").disabled:
		printerr("Shop must describe incompatible ranged weapons")
		return false
	if not _has_label(view.panel, "Shortbow x2") or _find_button(view.panel, "Sell Shortbow - 50 G") == null:
		printerr("Shop must disclose inventory quantity and sell value")
		return false
	view._shop_action("leave", "")
	view._open_equipment()
	if not _has_label(view.panel, sword_details) or not _has_label(view.panel, bow_details) or not _has_label(view.panel, "Shortbow x2") or not _has_label(view.panel, "Main Hand: Training Sword"):
		printerr("Inventory must disclose equipped and unequipped weapon details, including incompatible items")
		return false
	view._equipment_action("close", "", "")
	return true

func _has_label(node: Node, value: String) -> bool:
	if node == null:
		return false
	if node is Label and node.text == value:
		return true
	for child in node.get_children():
		if _has_label(child, value):
			return true
	return false
