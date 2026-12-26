extends Control

const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const WorldView = preload("res://engine/world/world_view.gd")
const AdventureView = preload("res://engine/adventure/adventure_view.gd")
const PartyView = preload("res://engine/party/party_view.gd")
const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const GameLocalization = preload("res://engine/content/game_localization.gd")
const LanguageView = preload("res://engine/presentation/language_view.gd")
const TitleView = preload("res://engine/presentation/title_view.gd")
const AudioShutdown = preload("res://engine/presentation/audio_shutdown.gd")
const SaveStore = preload("res://engine/adventure/save_store.gd")
const ManifestLoader = preload("res://engine/content/manifest_loader.gd")

@export_file("*.json") var manifest_path: String
var game_data: Dictionary
var source_game_data: Dictionary
var language_view: Control
var party: Array[Dictionary] = []
var party_view: Control
var title_view: Control
var save_path: String
var active_view: Control
var ui := UiSettings.new()
var atlas := PixelAtlas.new()
var app_backgrounded := false
var focus_lost := false
var exiting := false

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

## The label belongs to the bootstrap, so it survives view and map transitions.
func _add_debug_version(debug_build: bool) -> void:
	if not debug_build:
		return
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	if version.is_empty():
		version = "1.0.0" # Godot exporter's default version.
	var label := Label.new()
	label.name = "DebugVersion"
	label.text = "v%s · DEBUG" % version
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.focus_mode = Control.FOCUS_NONE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", Color(0.92, 0.92, 0.92))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.07, 0.08))
	label.add_theme_constant_override("outline_size", 2)
	label.z_index = 100
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	label.offset_left = -160
	label.offset_top = -14
	label.offset_right = -4
	label.offset_bottom = -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_add_debug_version(OS.is_debug_build())
	var result := ManifestLoader.load_manifest(manifest_path)
	if not result.ok:
		_show_configuration_error(result.errors)
		if DisplayServer.get_name() == "headless":
			get_tree().quit(1)
		return
	source_game_data = result.data
	game_data = source_game_data
	get_window().title = game_data.title
	atlas.setup(game_data.modules.get("adventure", {}).get("visuals", {}))
	ui = UiSettings.new(game_data.modules.get("presentation", {}))
	%Status.text = ui.text("foundation_ready", [game_data.title])
	if game_data.modules.has("adventure"):
		save_path = SaveStore.path_for(game_data.id)
		_open_title()
	elif game_data.modules.has("party"):
		_new_game()
	else:
		_open_world()
	print("Loaded game package: ", game_data.id)

func _clear_active() -> void:
	atlas.clear_area()
	if is_instance_valid(active_view):
		active_view.hide()
		remove_child(active_view)
		active_view.queue_free()
	active_view = null
	title_view = null
	party_view = null
	language_view = null

func _open_title() -> void:
	if exiting:
		return
	_clear_active()
	%Status.hide()
	var art: Texture2D
	var art_path: String = game_data.modules.get("presentation", {}).get("title_background", "")
	if not art_path.is_empty():
		art = load(manifest_path.get_base_dir().path_join(art_path))
	var view := TitleView.new()
	title_view = view
	_mount(view)
	view.setup(game_data.title, ui, art, SaveStore.has_save(save_path), game_data.modules.get("presentation", {}).get("title_music", {}))
	view.new_game.connect(_new_game)
	view.load_game.connect(_load_game)
	_apply_lifecycle()

func _new_game() -> void:
	if app_backgrounded or focus_lost:
		return
	var choices: Dictionary = source_game_data.modules.get("presentation", {}).get("language_choices", {})
	if choices.size() > 1:
		_clear_active()
		%Status.hide()
		var language := LanguageView.new()
		language_view = language
		_mount(language)
		language.setup(ui, choices)
		language.selected.connect(_select_language)
		language.cancelled.connect(_open_title)
		_apply_lifecycle()
	else:
		_start_party()

func _select_language(locale: String) -> void:
	if app_backgrounded or focus_lost or language_view == null:
		return
	if not source_game_data.modules.get("presentation", {}).get("language_choices", {}).has(locale):
		return
	_apply_language(locale)
	_start_party()

func _apply_language(locale: String) -> void:
	game_data = GameLocalization.apply(source_game_data, locale)
	ui = UiSettings.new(game_data.modules.get("presentation", {}))

func _start_party() -> void:
	_clear_active()
	party.clear()
	%Status.hide()
	var view := PartyView.new()
	party_view = view
	_mount(view)
	view.setup(game_data.modules.party, game_data.title, game_data.modules.get("adventure", {}).get("visuals", {}), ui, atlas)
	view.confirmed.connect(_party_confirmed)
	if source_game_data.modules.get("presentation", {}).get("language_choices", {}).size() > 1:
		view.enable_back()
		view.back_requested.connect(_new_game)
	_apply_lifecycle()

func _load_game() -> void:
	if app_backgrounded or focus_lost or not is_instance_valid(title_view):
		return
	var result := SaveStore.read(save_path, source_game_data)
	if result.is_empty():
		title_view.feedback.text = ui.text("load_failed")
		return
	_apply_language(result.locale)
	party.assign(result.party)
	_clear_active()
	_open_world(result.state)

func _save_game() -> void:
	if app_backgrounded or focus_lost or not active_view is AdventureView:
		return
	var view := active_view as AdventureView
	if not view.can_save():
		return
	var ok := SaveStore.write(save_path, game_data, view.state)
	view.state.message = ui.text("save_success" if ok else "save_failed")
	view._refresh()

func _party_confirmed(members: Array[Dictionary]) -> void:
	if app_backgrounded or focus_lost or party_view == null:
		return
	party = members
	_clear_active()
	_open_world()

## The exploration menu confirms unsaved progress before requesting exit.
## Retire the active view and let the audio mixer release its playback objects.
func _exit_game(view: AdventureView) -> void:
	if exiting or app_backgrounded or focus_lost or not is_instance_valid(view) or view != active_view:
		return
	if not view.menu_open or view.equipment_member >= 0 or view.presentation_battle != null or not view.state.can_manage_equipment():
		return
	exiting = true
	var tree := get_tree()
	_clear_active()
	await AudioShutdown.drain(tree)
	tree.quit()

func _open_world(restored_state: RefCounted = null) -> void:
	if game_data.modules.has("adventure"):
		%Status.hide()
		var adventure := AdventureView.new()
		_mount(adventure)
		adventure.save_requested.connect(_save_game)
		adventure.title_requested.connect(_open_title)
		adventure.exit_requested.connect(_exit_game.bind(adventure))
		adventure.setup(game_data.modules.adventure, party, ui, atlas, restored_state)
		_apply_lifecycle()
	elif game_data.modules.has("world"):
		%Status.hide()
		var view := WorldView.new()
		_mount(view)
		view.setup(game_data.modules.world.rows, game_data.title, party, ui)
		_apply_lifecycle()
	else:
		%Status.show()
