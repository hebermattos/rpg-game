extends Control

const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const WorldView = preload("res://engine/world/world_view.gd")
const AdventureView = preload("res://engine/adventure/adventure_view.gd")
const PartyView = preload("res://engine/party/party_view.gd")
const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const ManifestLoader = preload("res://engine/content/manifest_loader.gd")

@export_file("*.json") var manifest_path: String
var game_data: Dictionary
var party: Array[Dictionary] = []
var party_view: Control
var active_view: Control
var ui := UiSettings.new()
var atlas := PixelAtlas.new()
var app_backgrounded := false
var focus_lost := false

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			app_backgrounded = true
		NOTIFICATION_APPLICATION_RESUMED:
			app_backgrounded = false
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			focus_lost = true
		NOTIFICATION_APPLICATION_FOCUS_IN:
			focus_lost = false
		_:
			return
	_apply_lifecycle()

func _apply_lifecycle() -> void:
	if not is_inside_tree():
		return
	var suspended := app_backgrounded or focus_lost
	if is_instance_valid(active_view) and active_view.has_method("set_suspended"):
		active_view.set_suspended(suspended)
	get_tree().paused = suspended

func _mount(view: Control) -> void:
	active_view = view
	view.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(view)
	# Expand preserves the logical UI at 640x360, centered in any extra aspect-ratio space.
	view.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	view.offset_left = -320
	view.offset_top = -180
	view.offset_right = 320
	view.offset_bottom = 180

func _show_configuration_error(errors: Array) -> void:
	%Status.hide()
	var scroll := ScrollContainer.new()
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 24
	scroll.offset_top = 24
	scroll.offset_right = -24
	scroll.offset_bottom = -24
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var label := Label.new()
	label.text = ui.text("configuration_error") + "\n\n" + "\n".join(errors)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(label)
	push_error(label.text)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var result := ManifestLoader.load_manifest(manifest_path)
	if not result.ok:
		_show_configuration_error(result.errors)
		if DisplayServer.get_name() == "headless":
			get_tree().quit(1)
		return
	game_data = result.data
	atlas.setup(game_data.modules.get("adventure", {}).get("visuals", {}))
	ui = UiSettings.new(game_data.modules.get("presentation", {}))
	%Status.text = ui.text("foundation_ready", [game_data.title])
	if game_data.modules.has("party"):
		%Status.hide()
		var view := PartyView.new()
		party_view = view
		_mount(view)
		view.setup(game_data.modules.party, game_data.title, game_data.modules.get("adventure", {}).get("visuals", {}), ui, atlas)
		view.confirmed.connect(_party_confirmed)
		_apply_lifecycle()
	else:
		_open_world()
	print("Loaded game package: ", game_data.id)

func _party_confirmed(members: Array[Dictionary]) -> void:
	if app_backgrounded or focus_lost or party_view == null:
		return
	party = members
	party_view.hide()
	party_view.queue_free()
	party_view = null
	_open_world()

func _open_world() -> void:
	if game_data.modules.has("adventure"):
		%Status.hide()
		var adventure := AdventureView.new()
		_mount(adventure)
		adventure.setup(game_data.modules.adventure, party, ui, atlas)
		_apply_lifecycle()
	elif game_data.modules.has("world"):
		%Status.hide()
		var view := WorldView.new()
		_mount(view)
		view.setup(game_data.modules.world.rows, game_data.title, party, ui)
		_apply_lifecycle()
	else:
		%Status.show()
