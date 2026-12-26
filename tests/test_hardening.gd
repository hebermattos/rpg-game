extends SceneTree

const AudioTeardown = preload("res://tests/support/audio_teardown.gd")

const Reader = preload("res://engine/content/package_reader.gd")
const StrictJson = preload("res://engine/content/strict_json.gd")
const Validator = preload("res://engine/content/schema_validator.gd")
const Catalog = preload("res://engine/content/text_catalog.gd")
const Main = preload("res://games/demo/main.tscn")
const Battle = preload("res://engine/combat/turn_battle.gd")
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
	var invalid: Array[String] = [
		'{"a":1,"a":2}', '{"a":1,"\\u0061":2}', '[1,]', '{"a":1,}',
		'"bad\nline"', '"\\u0000"', '"\\uD800"', '"\\uDC00"', '"\\u+123"',
		'9007199254740992', '1e309', '01', '1.', '1e+', 'NaN', 'true false',
		"[".repeat(66) + "0" + "]".repeat(66)
	]
	var scanner := StrictJson.new()
	var path := "user://hardening-test.json"
	for value in invalid:
		check(not scanner.check(value).is_empty(), "Strict parser rejects " + value)
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(value)
		file.close()
		check(not Reader.read_json(path).ok, "Package reader rejects malformed JSON")
	var valid := '{"unicode":"\\uD83D\\uDE00","num":-1.25e2,"list":[true,false,null]}'
	check(scanner.check(valid).is_empty(), "Valid Unicode and numeric syntax")
	check(scanner.check("9007199254740991").is_empty() and scanner.check("-9007199254740991").is_empty(), "Strict parser accepts both exact integer boundaries")
	check(not scanner.check("-9007199254740992").is_empty(), "Strict parser rejects values below the exact integer range")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(valid)
	file.close()
	check(Reader.read_json(path).ok, "Valid Unicode survives package reader")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var schema := {"type":"object", "maxProperties":2, "propertyNames":{"type":"string","pattern":"^[a-z]+$(?![\\s\\S])"}}
	check(Validator.validate({"a":1}, schema).is_empty(), "Dynamic property names accepted")
	check(not Validator.validate({"a\n":1}, schema).is_empty(), "Trailing newline ID rejected")
	check(not Validator.validate({"a":1,"b":2,"c":3}, schema).is_empty(), "Dynamic properties bounded")
	var values: Array = []
	values.resize(200)
	values.fill(false)
	check(Validator.validate(values, {"type":"array","items":{"type":"string"}}).size() == 64, "Validation error budget")
	check(Catalog.new().text("enemy_hit", ["{2}", "{0}", 5]) == " {2} hits {0} for 5.", "Template substitutes arguments exactly once")
	var main := Main.instantiate()
	root.add_child(main)
	main.title_view.start_button.pressed.emit()
	if main.language_view != null:
		main.language_view.buttons["en"].pressed.emit()
	if main.party_view == null:
		check(false, "Demo launches")
		quit(1)
		return
	var atlas = main.party_view.atlas
	var members: Array[Dictionary] = main.party_view.roster.snapshot()
	main._party_confirmed(members)
	var view = main.active_view
	check(view.atlas == atlas and not atlas.textures.is_empty(), "Atlas shared across screens")
	check(not view.state.config.has("visuals") and not view.initial_config.has("visuals"), "Gameplay snapshots exclude visual data")
	var battle := Battle.new()
	var state = view.state
	state._start_battle("mire_slime")
	battle = state.battle
	check(not battle.can_use({}) and battle.remaining_uses(-1, {}) == 0, "Invalid skill and slot are rejected")
	battle.turn = -1
	check(not battle.act("attack") and battle.available_skills().is_empty(), "Invalid turn cannot index party")
	for member: Dictionary in state.members:
		member.hp = 0
	state.battle = null
	state._start_battle("mire_slime")
	check(state.game_over and state.battle == null, "All-defeated party cannot enter a stuck battle")
	main.queue_free()
	await AudioTeardown.drain(self)
	print("%d hardening checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
