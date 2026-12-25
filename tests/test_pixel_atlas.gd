extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const Atlas = preload("res://engine/presentation/pixel_atlas.gd")
const State = preload("res://engine/adventure/adventure_state.gd")
const Renderer = preload("res://engine/presentation/map_renderer.gd")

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
	# The city-only potion sign is no longer resident in the shared atlas.
	if atlas.texture("potion_sign") != null:
		printerr("Local city sprite loaded at startup")
		quit(1)
		return
	var city: Dictionary = loaded.data.modules.adventure.maps.filter(func(area: Dictionary) -> bool: return area.id == "village")[0]
	atlas.activate_map(city)
	if atlas.texture("potion_sign") == null or atlas.area_textures.size() != 1:
		printerr("City sprite not loaded on arrival")
		quit(1)
		return
	atlas.clear_area()
	if atlas.texture("potion_sign") != null:
		printerr("Local city sprite retained after leaving")
		quit(1)
		return
	var invalid_city := city.duplicate(true)
	invalid_city.art.sprite_groups = [{"grass": data.sprites.grass}]
	if Atlas.validate_map(invalid_city, data).is_empty():
		printerr("Invalid local/shared ID collision accepted")
		quit(1)
		return
	invalid_city = city.duplicate(true)
	invalid_city.art.sprite_groups = [{"potion_sign": invalid_city.art.sprites.potion_sign}]
	if Atlas.validate_map(invalid_city, data).is_empty():
		printerr("Duplicate local sprite accepted")
		quit(1)
		return
	for id: String in data.hero_sprites:
		if atlas.hero(id) == null or atlas.hero(id).get_size() != Vector2(16, 16):
			printerr("Missing hero art: ", id)
			quit(1)
			return
	var enemy_patterns: Array = []
	for id: String in data.enemy_sprites:
		if atlas.enemy(id) == null or atlas.enemy(id).get_size() != Vector2(16, 16):
			printerr("Missing monster art: ", id)
			quit(1)
			return
		var pattern: Array = data.sprites[data.enemy_sprites[id]]
		if pattern in enemy_patterns:
			printerr("Duplicate monster art: ", id)
			quit(1)
			return
		enemy_patterns.append(pattern)
	for map: Dictionary in loaded.data.modules.adventure.maps:
		if atlas.theme_for(map).is_empty():
			printerr("Missing map theme")
			quit(1)
			return
	# Every direction retains an original standing pose and two distinct steps.
	for hero_id: String in data.hero_sprites.values():
		var directions: Dictionary = data.animation.directional_sprites[hero_id]
		var poses: Array = [hero_id, directions.up, directions.right]
		for base: String in poses:
			var frames: Array = data.animation.walk_frames[base]
			if frames.size() != 4 or frames[1] != base or frames[3] != base:
				printerr("Invalid hero walk cycle: ", base)
				quit(1)
				return
			if data.sprites[frames[0]] == data.sprites[base] or data.sprites[frames[2]] == data.sprites[base] or data.sprites[frames[0]] == data.sprites[frames[2]]:
				printerr("Walk cycle must contain three distinct poses: ", base)
				quit(1)
				return
			for frame: String in frames:
				if atlas.texture(frame) == null or atlas.texture(frame).get_size() != Vector2(16, 16):
					printerr("Missing directional frame: ", frame)
					quit(1)
					return
		if data.sprites[hero_id] == data.sprites[directions.up] or data.sprites[hero_id] == data.sprites[directions.right] or data.sprites[directions.up] == data.sprites[directions.right]:
			printerr("Hero directions must be distinct: ", hero_id)
			quit(1)
			return
	for npc_id: String in ["villager_mira", "villager_tomas", "merchant", "doctor"]:
		if atlas.texture(npc_id) == null or atlas.texture(npc_id).get_size() != Vector2(16, 16):
			printerr("Missing NPC art: ", npc_id)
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
	var cottage_count := 0
	for map: Dictionary in loaded.data.modules.adventure.maps:
		if map.id != "starter_village":
			continue
		for entry: Dictionary in map.layers.objects:
			if atlas.texture(entry.sprite) == null:
				printerr("Missing village decoration")
				quit(1)
				return
			if entry.sprite.begins_with("cottage_"):
				cottage_count += 1
				var cell := Vector2i(int(entry.x), int(entry.y))
				var symbol := State.tile_in(map.rows, cell)
				var clinic_door := cell == Vector2i(3, 3) and symbol == "D"
				if State.is_walkable(map, symbol) and not clinic_door:
					printerr("Cottage must occupy blocked terrain")
					quit(1)
					return
		for entry: Dictionary in map.layers.ground:
			if atlas.texture(entry.sprite) == null:
				printerr("Missing village path")
				quit(1)
				return
	if cottage_count != 12:
		printerr("Expected two complete six-tile cottages")
		quit(1)
		return
	var renderer := Renderer.new()
	var indices := {}
	for x in 15:
		var cell := Vector2i(x, 3)
		var index := renderer._variant_index(cell, 2)
		if index != renderer._variant_index(cell, 2) or index < 0 or index > 1:
			printerr("Invalid terrain variation")
			renderer.free()
			quit(1)
			return
		indices[index] = true
	renderer.free()
	if indices.size() != 2:
		printerr("Terrain variation must use both textures")
		quit(1)
		return
	print("Pixel atlas and village art checks passed")
	quit(0)
