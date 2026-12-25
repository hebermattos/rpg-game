extends SceneTree

const Main = preload("res://games/demo/main.tscn")
const AdventureView = preload("res://engine/adventure/adventure_view.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	main.title_view.start_button.pressed.emit()
	var view: Control = main.party_view
	if view == null or view.selectors.size() != 4:
		printerr("Expected four party selectors")
		quit(1)
		return
	var selector: OptionButton = view.selectors[0]
	selector.select(7)
	selector.item_selected.emit(7)
	if view.roster.choices[0] != "bard" or not view.details.get_parsed_text().contains(view.roster.classes_by_id["bard"].skills[0].name):
		printerr("Selection or details failed")
		quit(1)
		return
	var start: Button
	for child in view.get_children():
		if child is Button and child.text == "Begin adventure":
			start = child
	if start == null:
		printerr("Start button not found")
		quit(1)
		return
	start.pressed.emit()
	if main.party.size() != 4 or main.party[0].class_id != "bard":
		printerr("Selected party not retained")
		quit(1)
		return
	var world: Control
	for child in main.get_children():
		if child is AdventureView:
			world = child
	if world == null or not world.state.move(Vector2i.RIGHT):
		printerr("Exploration did not start")
		quit(1)
		return
	print("5 party UI integration checks passed")
	quit(0)
