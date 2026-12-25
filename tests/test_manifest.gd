extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Validator = preload("res://engine/content/schema_validator.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	var demo := Loader.load_manifest("res://games/demo/game.json")
	if not demo.ok:
		for error: String in demo.errors:
			printerr("Manifest: ", error)
	_check(demo.ok, "demo loads")
	_check(demo.data.get("id") == "last_adventure", "Last Adventure game id")
	_check(demo.data.get("modules", {}).has("world"), "world module loaded")
	_check(typeof(demo.data.get("schema_version")) == TYPE_INT, "version normalized")
	var alternate := Loader.load_manifest("res://tests/fixtures/alternate.json")
	_check(alternate.ok and alternate.data.get("id") == "sky_archive", "alternate content")
	_check(alternate.data.get("modules") == {}, "defaults applied")
	var invalid := Loader.load_manifest("res://tests/fixtures/invalid.json")
	_check(not invalid.ok and invalid.errors.size() == 4, "invalid version, id, title, property")
	_check(not Loader.load_manifest("res://tests/fixtures/malformed.json").ok, "malformed JSON")
	_check(not Loader.load_manifest("res://tests/fixtures/absent.json").ok, "missing file")
	_check(not Validator.validate("x", {"type": "string", "unsupported": true}).is_empty(), "fail closed")
	_check(not Validator.validate({}, {"type": "object", "required": ["id"]}).is_empty(), "required field")
	_check(not Validator.validate(true, {"type": "integer"}).is_empty(), "boolean is not integer")
	_check(Validator.validate(0.2, {"type": "number", "minimum": 0}).is_empty(), "fractional scaling accepted")
	_check(not Validator.validate(true, {"type": "number"}).is_empty(), "boolean is not number")
	_check(Validator.validate(["a", "b"], {"type": "array", "uniqueItems": true}).is_empty(), "unique array accepted")
	_check(not Validator.validate(["a", "a"], {"type": "array", "uniqueItems": true}).is_empty(), "duplicate array rejected")
	print("%d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)
