extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Atlas = preload("res://engine/presentation/pixel_atlas.gd")

func _initialize() -> void:
	var loaded := Loader.load_manifest("res://games/demo/game.json")
	if not loaded.ok:
		printerr(loaded.errors)
		quit(1)
		return
	var data: Dictionary = loaded.data.modules.adventure.visuals
	var atlas := Atlas.new()
	atlas.setup(data)
	if atlas.textures.size() != data.sprites.size():
		printerr("Missing cached textures")
		quit(1)
		return
	for id: String in data.hero_sprites:
		if atlas.hero(id) == null or atlas.hero(id).get_size() != Vector2(16, 16):
			printerr("Missing hero art: ", id)
			quit(1)
			return
	for id: String in data.enemy_sprites:
		if atlas.enemy(id) == null or atlas.enemy(id).get_size() != Vector2(16, 16):
			printerr("Missing monster art: ", id)
			quit(1)
			return
	for map: Dictionary in loaded.data.modules.adventure.maps:
		if atlas.theme_for(map).is_empty():
			printerr("Missing map theme")
			quit(1)
			return
	var bad := data.duplicate(true)
	bad.hero_sprites.warrior = "missing"
	if Atlas.validate(bad).is_empty():
		printerr("Missing sprite reference accepted")
		quit(1)
		return
	bad = data.duplicate(true)
	bad.animation.walk_frames.warrior[0] = "missing"
	if Atlas.validate(bad).is_empty():
		printerr("Missing animation frame accepted")
		quit(1)
		return
	print("17 pixel atlas checks passed")
	quit(0)
