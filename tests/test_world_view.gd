extends SceneTree

const View = preload("res://engine/world/world_view.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var view := View.new()
	root.add_child(view)
	view.setup(["#####", "#PET#", "#####"], "Test")
	var right: Button
	var restart: Button
	for child in view.get_children():
		if child is Button and child.text == "→":
			right = child
		if child is Button and child.text == "Restart":
			restart = child
	if right == null or restart == null:
		printerr("Directional or restart button missing")
		quit(1)
		return
	right.pressed.emit()
	if view.world.player != Vector2i(2, 1):
		printerr("Directional control failed")
		quit(1)
		return
	var key := InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.pressed = true
	view._unhandled_key_input(key)
	if not view.world.collected:
		printerr("Keyboard input failed")
		quit(1)
		return
	restart.pressed.emit()
	if view.world.collected or view.world.player != Vector2i(1, 1):
		printerr("Restart control failed")
		quit(1)
		return
	print("3 UI input checks passed")
	quit(0)
