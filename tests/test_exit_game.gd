extends SceneTree
## Exercise the real exploration-menu exit path. A successful test ends
## through the app's own quit call, not through the test harness.

const Main = preload("res://games/demo/main.tscn")
const SaveStore = preload("res://engine/adventure/save_store.gd")
const AdventureView = preload("res://engine/adventure/adventure_view.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)

func _button(panel: Node, label: String) -> Button:
	for child in panel.get_children():
		if child is Button and child.text == label:
			return child
	return null

func _run() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	var path := "user://exit_test_%d.json" % OS.get_process_id()
	main.save_path = path
	main._new_game()
	main._select_language("pt_br")
	main._party_confirmed(main.party_view.roster.snapshot())
	var view := main.active_view as AdventureView
	if view == null:
		quit(1)
		return
	view.state.gold = 10
	check(SaveStore.write(path, main.game_data, view.state), "First checkpoint written")
	view.state.gold = 20
	check(SaveStore.write(path, main.game_data, view.state), "Second checkpoint written")
	var backup := SaveStore.backup_path(path)
	var primary_text := FileAccess.get_file_as_string(path)
	var backup_text := FileAccess.get_file_as_string(backup)
	view.state.gold = 30

	view._request_exit()
	check(not is_instance_valid(view.leave_dialog) and not main.exiting, "Cannot exit directly from exploration")
	view.overlay_buttons.menu.pressed.emit()
	var exit_button := _button(view.panel, "Sair do jogo")
	check(exit_button != null, "Localized exit button appears in the party menu")
	if exit_button == null:
		quit(1)
		return
	await process_frame
	var rect := exit_button.get_global_rect()
	check(view.get_viewport_rect().encloses(rect), "Exit button fits the display")
	for label: String in ["Salvar", "Menu", "Continuar"]:
		var button := _button(view.panel, label)
		check(button != null and not rect.intersects(button.get_global_rect()), "Exit does not overlap " + label)

	exit_button.pressed.emit()
	var dialog := view.leave_dialog
	check(is_instance_valid(dialog) and dialog.dialog_text == view.ui.text("exit_confirm") and dialog.ok_button_text == "Sair do jogo" and dialog.cancel_button_text == "Cancelar", "Exit requires localized confirmation")
	if not is_instance_valid(dialog):
		quit(1)
		return
	check(not view.can_save() and not main.exiting, "Pending confirmation blocks other actions without exiting")
	exit_button.pressed.emit()
	check(view.leave_dialog == dialog, "Repeated request cannot open duplicate confirmation")
	dialog.canceled.emit()
	await process_frame
	await process_frame
	check(not is_instance_valid(view.leave_dialog) and view.menu_open and not main.exiting and view.state.gold == 30, "Cancel preserves menu and unsaved progress")
	exit_button.pressed.emit()
	main._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	view.leave_dialog.confirmed.emit()
	main._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	main._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await process_frame
	await process_frame
	check(not main.exiting and not is_instance_valid(view.leave_dialog), "Confirmation while suspended cannot exit")

	exit_button.pressed.emit()
	if not is_instance_valid(view.leave_dialog):
		check(false, "Final confirmation opens")
		quit(1)
		return
	view.leave_dialog.confirmed.emit()
	check(main.exiting and main.active_view == null, "Confirmed exit detaches the active game view")
	await process_frame
	check(FileAccess.get_file_as_string(path) == primary_text and FileAccess.get_file_as_string(backup) == backup_text, "Exit neither autosaves nor deletes either checkpoint")
	check(SaveStore.read(path, main.game_data).state.gold == 20, "Last explicit save remains loadable")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(backup)
	print("%d exit game checks, %d failures" % [checks, failures])
	if failures != 0:
		quit(1)
		return
	# Only the production exit handler can complete the successful test.
	await create_timer(3.0, true, false, true).timeout
	printerr("FAIL: Confirmed exit never quit the game")
	quit(1)
