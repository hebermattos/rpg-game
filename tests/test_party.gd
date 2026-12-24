extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Roster = preload("res://engine/party/party_roster.gd")
const Validator = preload("res://engine/content/schema_validator.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	var loaded := Loader.load_manifest("res://games/demo/game.json")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	var config: Dictionary = loaded.data.modules.party
	check(config.classes.size() == 8, "eight classes")
	check(int(config.size) == 4, "party size")
	check(Roster.validate_config(config).is_empty(), "valid config")
	var roster := Roster.new()
	roster.setup(config)
	var defaults := roster.snapshot()
	check(defaults.size() == 4, "four members")
	check(defaults[0].class_id == "warrior" and defaults[3].class_id == "cleric", "default classes")
	check(defaults[0].row == "front" and defaults[1].row == "front", "front row")
	check(defaults[2].row == "back" and defaults[3].row == "back", "back row")
	check(int(defaults[0].attributes.strength) == 8 and defaults[0].skills.size() == 10, "attributes and skills")
	check(roster.select_class(0, "cleric"), "duplicates allowed")
	check(roster.snapshot()[0].class_id == "cleric", "selection applied")
	check(not roster.select_class(4, "bard") and not roster.select_class(0, "missing"), "reject invalid slot or class")
	var copy := roster.snapshot()
	copy[0].attributes.strength = 999
	check(int(roster.snapshot()[0].attributes.strength) == 3, "runtime snapshots independent")
	var strict: Dictionary = config.duplicate(true)
	strict.allow_duplicates = false
	roster.setup(strict)
	check(not roster.select_class(0, "cleric"), "duplicates disabled")
	check(roster.select_class(0, "bard"), "unique class allowed")
	var strength_max := 0
	for attribute: Dictionary in strict.attributes:
		if attribute.id == "strength":
			strength_max = int(attribute.maximum)
			break
	strict.classes[0].attributes.strength = strength_max
	check(Roster.validate_config(strict).is_empty(), "accept maximum stat")
	strict.classes[0].attributes.strength = strength_max + 1
	check(not Roster.validate_config(strict).is_empty(), "reject out-of-bounds stat")
	strict = config.duplicate(true)
	strict.default_classes[0] = "missing"
	check(not Roster.validate_config(strict).is_empty(), "reject missing reference")
	var other: Dictionary = config.duplicate(true)
	other.size = 2
	other.front_row_size = 1
	other.default_classes = ["warrior", "bard"]
	check(Roster.validate_config(other).is_empty(), "alternate party size")
	roster.setup(other)
	check(roster.snapshot().size() == 2 and roster.snapshot()[1].row == "back", "config-driven formation")
	check(not Validator.validate(0, {"type": "integer", "minimum": 1}).is_empty(), "schema minimum")
	check(not Validator.validate({"strength": "wrong"}, {"type": "object", "additionalProperties": {"type": "integer"}}).is_empty(), "dynamic attributes validated")
	print("%d party checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)
