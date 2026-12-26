extends SceneTree

const AudioTeardown = preload("res://tests/support/audio_teardown.gd")

const Loader = preload("res://engine/content/manifest_loader.gd")
const State = preload("res://engine/adventure/adventure_state.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const Main = preload("res://games/demo/main.tscn")
const SaveStore = preload("res://engine/adventure/save_store.gd")
const AdventureView = preload("res://engine/adventure/adventure_view.gd")
const Currency = preload("res://engine/economy/currency.gd")
const Progression = preload("res://engine/party/progression.gd")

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
	var main := Main.instantiate()
	root.add_child(main)
	var path := "user://save_test_%d.json" % OS.get_process_id()
	main.save_path = path
	main._open_title()
	check(main.title_view.load_button.disabled, "Load disabled with no save")
	var has_art := false
	var has_title := false
	for child in main.title_view.get_children():
		if child is TextureRect and child.texture != null:
			has_art = true
		if child is Label and child.text == "Last Adventure":
			has_title = true
	check(has_art, "Demo title includes configured art")
	check(has_title and main.get_window().title == "Last Adventure", "Game and window use the Last Adventure title")
	check(main.game_data.id == "last_adventure", "Game uses the Last Adventure save identity")
	main.title_view.start_button.pressed.emit()
	if main.language_view != null:
		main.language_view.buttons["en"].pressed.emit()
	check(main.party_view != null, "New game opens party selection")
	main._party_confirmed(main.party_view.roster.snapshot())
	var view: AdventureView = main.active_view
	var state = view.state
	check(view.can_save(), "Exploration supports saving")
	state.gold = 777
	state.map_id = "outskirts"
	state.player = Vector2i(1, 1)
	# Locate a valid floor instead of assuming a particular demo map coordinate.
	for y in state.current_map().rows.size():
		var x: int = state.current_map().rows[y].find(".")
		if x >= 0:
			state.player = Vector2i(x, y)
			break
	state.equipment.add("iron_sword")
	state.equip_inventory(0, "main_hand", "iron_sword")
	state.equipment.add("shortbow", 2)
	state.swap_formation(0, 3)
	state.members[0].hp -= 3
	state.members[0].mp -= 1
	Progression.award(state.members[0], 100, state.config.progression, state.config.vitality_attribute, state.config.hp_per_vitality)
	state.random_encounters.reset(state.current_map().random_encounters)
	state.random_encounters.safe_steps_remaining = 1
	# Persist a real fixed encounter marker if present.
	for map: Dictionary in state.config.maps:
		for event: Dictionary in map.get("encounters", []):
			state.mark_defeated("%s:%d:%d" % [map.id, int(event.x), int(event.y)])
	var before := SaveStore.snapshot(main.game_data.id, state)
	view.overlay_buttons.menu.pressed.emit()
	var save_button: Button
	for child in view.panel.get_children():
		if child is Button and child.text == "Save":
			save_button = child
	check(save_button != null, "Save button available in the party menu")
	if save_button == null:
		quit(1)
		return
	save_button.pressed.emit()
	check(FileAccess.file_exists(path) and view.status.text == "Game saved.", "Save button writes local progress")
	var read := SaveStore.read(path, main.game_data)
	check(not read.is_empty(), "Save parses and restores")
	if read.is_empty():
		DirAccess.remove_absolute(path)
		quit(1)
		return
	check(SaveStore.snapshot(main.game_data.id, read.state) == before, "Complete gameplay snapshot round trip")
	var old_text := FileAccess.get_file_as_string(path)
	state._start_battle("mire_slime")
	check(not view.can_save() and not SaveStore.write(path, main.game_data, state), "Saving during battle is rejected")
	check(FileAccess.get_file_as_string(path) == old_text, "Rejected write preserves prior save")
	state.battle = null
	state.gold = 888
	check(SaveStore.write(path, main.game_data, state), "Saving again replaces slot")
	var backup := SaveStore.backup_path(path)
	check(FileAccess.get_file_as_string(backup) == old_text, "Previous validated generation is backed up byte for byte")
	var current_text := FileAccess.get_file_as_string(path)
	# Simulate a failed backup write without disturbing the existing saves.
	DirAccess.make_dir_absolute(backup + ".tmp")
	state.gold = 999
	check(not SaveStore.write(path, main.game_data, state) and FileAccess.get_file_as_string(path) == current_text and FileAccess.get_file_as_string(backup) == old_text, "Backup rotation failure preserves both generations")
	DirAccess.remove_absolute(backup + ".tmp")
	view._request_title()
	check(view.title_dialog != null, "Return title requires confirmation")
	view.title_dialog.confirmed.emit()
	check(main.title_view != null, "Returning to title opens the menu")
	check(not main.title_view.load_button.disabled, "Load enabled when a save exists")
	main.title_view.load_button.pressed.emit()
	view = main.active_view
	check(view is AdventureView and view.state.gold == 888 and view.state.equipment.inventory.get("shortbow") == 2, "Load button resumes saved exploration")
	check(view.state.members[0].equipment.main_hand == "iron_sword" and view.state.members[0].row == "back" and view.state.members[0].level == 2, "Load restores equipment, formation and level")
	main._open_title()
	main.title_view.start_button.pressed.emit()
	if main.language_view != null:
		main.language_view.buttons["en"].pressed.emit()
	main._party_confirmed(main.party_view.roster.snapshot())
	check(main.active_view.state.gold == main.game_data.modules.adventure.starting_gold, "New game starts fresh")
	check(FileAccess.file_exists(path), "New game does not erase existing save")
	var invalid := before.duplicate(true)
	invalid.version = 99
	check(SaveStore.restore(invalid, main.game_data).is_empty(), "Reject incompatible format version")
	invalid.version = true
	check(SaveStore.restore(invalid, main.game_data).is_empty(), "Reject nonnumeric format version")
	invalid = before.duplicate(true)
	invalid.game_id = "other"
	check(SaveStore.restore(invalid, main.game_data).is_empty(), "Reject other package")
	invalid = before.duplicate(true)
	invalid.members[0].equipment.main_hand = "missing"
	check(SaveStore.restore(invalid, main.game_data).is_empty(), "Reject unknown equipment")
	invalid = before.duplicate(true)
	invalid.position = [999, 999]
	check(SaveStore.restore(invalid, main.game_data).is_empty(), "Reject invalid position")
	invalid = before.duplicate(true)
	invalid.gold = Currency.MAX_BALANCE
	var boundary := SaveStore.restore(invalid, main.game_data)
	check(not boundary.is_empty() and boundary.state.gold == Currency.MAX_BALANCE, "Save accepts maximum exact currency balance")
	invalid.gold = Currency.MAX_BALANCE + 1
	check(SaveStore.restore(invalid, main.game_data).is_empty(), "Save rejects balances outside interoperable integer range")
	check(main.game_data.modules.adventure.has("visuals") and not boundary.state.config.has("visuals"), "Save restoration omits visuals without mutating the source package")
	_corrupt(path)
	var recovered := SaveStore.read(path, main.game_data)
	check(not recovered.is_empty() and recovered.recovered and recovered.state.gold == 777, "Invalid primary recovers previous validated generation")
	DirAccess.remove_absolute(path)
	main._open_title()
	check(not main.title_view.load_button.disabled, "Backup-only save is available in the title")
	main.title_view.load_button.pressed.emit()
	check(main.active_view is AdventureView and main.active_view.state.gold == 777 and main.active_view.state.message.begins_with("Recovered previous save."), "Backup recovery is communicated in game")
	var recovered_state: State = main.active_view.state
	recovered_state.gold = Currency.MAX_BALANCE
	_corrupt(path)
	check(SaveStore.write(path, main.game_data, recovered_state), "Valid save replaces corrupted primary")
	check(FileAccess.get_file_as_string(backup) == old_text, "Corrupted primary never overwrites the good backup")
	check(SaveStore.read(path, main.game_data).state.gold == Currency.MAX_BALANCE, "Maximum currency survives JSON round trip")
	_corrupt(path)
	_corrupt(backup)
	main._open_title()
	main.title_view.load_button.pressed.emit()
	check(main.title_view != null and main.title_view.feedback.text == "The save is damaged or incompatible.", "Two corrupt generations leave title usable")
	var alternate: Dictionary = Loader.load_manifest("res://tests/fixtures/reuse.json").data
	var roster := Roster.new()
	roster.setup(alternate.modules.party)
	var other := State.new()
	other.setup(alternate.modules.adventure, roster.snapshot())
	other.move(Vector2i.RIGHT)
	other.combat_action("skill:burst")
	var alternate_save := SaveStore.snapshot(alternate.id, other)
	var alternate_restore := SaveStore.restore(alternate_save, alternate)
	check(not alternate_restore.is_empty() and alternate_restore.state.world_progress.all_keys() == other.world_progress.all_keys() and not other.world_progress.all_keys().is_empty(), "Fixed encounters persist in alternate package without mana or progression")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(backup)
	main.queue_free()
	await AudioTeardown.drain(self)
	print("%d save and title checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _corrupt(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"version":')
	file.close()
