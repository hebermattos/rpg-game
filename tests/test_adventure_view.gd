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
	if view.state.healer.is_empty() or view.panel == null:
		printerr("Treatment UI not visible")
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
	print("10 adventure UI checks passed")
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
