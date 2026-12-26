extends SceneTree

const AudioTeardown = preload("res://tests/support/audio_teardown.gd")

const Loader = preload("res://engine/content/manifest_loader.gd")
const UiSettings = preload("res://engine/presentation/ui_settings.gd")
const Main = preload("res://games/demo/main.tscn")
const Roster = preload("res://engine/party/party_roster.gd")
const Adventure = preload("res://engine/adventure/adventure_view.gd")
const PackageReader = preload("res://engine/content/package_reader.gd")
class TrackingAdventure extends Adventure:
	var full_refreshes := 0

	func _refresh() -> void:
		full_refreshes += 1
		super._refresh()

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
	var schema := PackageReader.new().read("res://schemas/game.schema.json", "$ref")
	check(schema.ok and schema.data.properties.modules.properties.adventure.properties.maps.items.has("properties"), "Modular schema expands")
	var demo := Loader.load_manifest("res://games/demo/game.json")
	if not demo.ok:
		printerr(demo.errors)
		quit(1)
		return
	var settings: Dictionary = demo.data.modules.presentation.duplicate(true)
	var en := UiSettings.new(settings)
	check(en.text("begin") == "Begin adventure" and en.text("battle_header", ["Enemy", 3, 10]) == "Battle  |  Enemy  3/10 HP", "Default English formatting")
	settings.locale = "pt_br"
	var pt := UiSettings.new(settings)
	check(pt.text("attack") == "Atacar" and pt.text("enemy_hit", ["A", "B", 5]) == " A causa 5 de dano a B.", "Portuguese and reordered placeholders")
	var broken := settings.duplicate(true)
	broken.locales.pt_br.enemy_hit = "{0} {1}"
	check(not UiSettings.validate(broken).is_empty(), "Missing translation argument rejected")
	broken = settings.duplicate(true)
	broken.layout.map = [500, 50, 400, 250]
	check(not UiSettings.validate(broken).is_empty(), "Out-of-bounds UI rectangle rejected")
	broken = settings.duplicate(true)
	broken.locale = "missing"
	check(not UiSettings.validate(broken).is_empty(), "Unknown locale rejected")
	var main := Main.instantiate()
	main.manifest_path = "res://tests/fixtures/reuse.json"
	root.add_child(main)
	main.title_view.start_button.pressed.emit()
	if main.language_view != null:
		main.language_view.buttons["en"].pressed.emit()
	check(main.party_view != null and main.party_view.selectors.size() == 2, "Unrelated package starts with two heroes")
	var begin: Button
	for child in main.party_view.get_children():
		if child is Button and child.text == "Start test":
			begin = child
	check(begin != null, "Alternate locale appears on actual party button")
	if begin == null:
		quit(1)
		return
	begin.pressed.emit()
	var view: Adventure = main.active_view
	check(view.state.members.size() == 2 and view.state.player == Vector2i(1, 1), "Alternative formation and map loaded")
	check(view.state.members[0].max_hp == 15 and view.state.gold == 7, "Different attributes, HP formula and starting gold")
	check(view.ui.color("background") == Color("#112233") and view.header.position == Vector2(12, 6), "Alternative theme and placement applied")
	check(view.map_canvas.size == Vector2(400, 250) and view.map_canvas.tile_size == 32.0, "Alternative camera settings applied")
	check(view.status.text == "Inspect the station.", "Alternate state message")
	var terrain_count := view.map_canvas.terrain_rebuilds
	view._idle_tick()
	view._redraw_map()
	check(view.map_canvas.terrain_rebuilds == terrain_count, "Idle and camera changes do not rebuild terrain")
	view._move(Vector2i.RIGHT)
	check(view.state.battle != null and view.state.battle.enemy.name == "Sentinel", "Custom enemy appearance and fixed encounter valid without art")
	var strike: Button
	for child in view.panel.get_children():
		if child is Button and child.text == "Strike":
			strike = child
	check(strike != null, "Localized attack button")
	view._combat("skill:burst")
	check(view.state.battle == null and view.state.gold == 11, "Alternate skill and reward resolve")
	check(view.status.text.contains("Success!") and view.status.text.contains("Award: 4."), "Alternate translated combat result")
	check(view.map_canvas.terrain_rebuilds == terrain_count + 1, "Defeated fixed encounter invalidates terrain cache")
	await process_frame
	main.queue_free()
	# Verify both cache layers on the original pixel-art demo.
	var roster := Roster.new()
	roster.setup(demo.data.modules.party)
	var other := TrackingAdventure.new()
	root.add_child(other)
	other.setup(demo.data.modules.adventure, roster.snapshot(), pt)
	check(other.status.text == "Explore a vila de Fernbrook. Saia pelo portão sul para viajar pela ilha.", "Portuguese exploration on actual demo")
	var count := other.map_canvas.terrain_rebuilds
	var refreshes := other.full_refreshes
	var previous_cell := other.state.player
	other._move(Vector2i.RIGHT)
	check(other.state.player != previous_cell and other.full_refreshes == refreshes, "Ordinary movement does not rebuild modal or layout state")
	check(other.status.text == other.state.message and other.header.text.contains(other.state.current_map().name), "Lightweight movement refresh preserves location text")
	other._process(0.08)
	other._idle_tick()
	check(other.map_canvas.terrain_rebuilds == count, "Walking and idle only redraw dynamic actor")
	other.state._start_battle("mire_slime")
	other._refresh()
	check(other.full_refreshes == refreshes + 1 and other.panel != null and not other.controls.visible, "Modal refresh remains available for combat")
	var arena_count := other.battle_renderer.arena_rebuilds
	other._idle_tick()
	other._combat("attack")
	other._process(0.1)
	check(other.battle_renderer.arena_rebuilds == arena_count, "Battle animation preserves static background")
	other.queue_free()
	await AudioTeardown.drain(self)
	print("%d engine reuse checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
