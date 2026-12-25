extends RefCounted
## Builds cached nearest-filtered pixel textures from original game-pack pixel data.

var textures: Dictionary = {}
var definition: Dictionary = {}
var area_textures: Dictionary = {}
var area_id := ""
var area_builds := 0

const MAX_SPRITES := 512

## Called after schema validation. All consumers retain the flat sprite catalog.
## Reject collisions rather than allowing one group to overwrite another.
static func normalize_catalog(data: Dictionary) -> Array[String]:
	if not data.has("sprite_groups"):
		return []
	var sprites: Dictionary = data.sprites.duplicate()
	for group: Dictionary in data.sprite_groups:
		for id: String in group:
			if sprites.has(id):
				return ["Visuals: duplicate sprite ID '%s'" % id]
			if sprites.size() >= MAX_SPRITES:
				return ["Visuals: combined catalog exceeds %d sprites" % MAX_SPRITES]
			sprites[id] = group[id]
	data.sprites = sprites
	data.erase("sprite_groups")
	return []

static func validate_pixels(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	for key: String in data.palette:
		if key.length() != 1 or key == ".":
			errors.append("Visuals: invalid palette symbol '%s'" % key)
	for id: String in data.sprites:
		for row: String in data.sprites[id]:
			for token: String in row:
				if token != "." and not data.palette.has(token):
					errors.append("Visuals: unknown palette symbol in '%s'" % id)
					break
	return errors

static func theme_references(theme: Dictionary) -> Array:
	var ids: Array = theme.floor.duplicate()
	ids.append_array([theme.wall, theme.portal, theme.healer, theme.battle_floor])
	if theme.has("interior_wall"):
		ids.append(theme.interior_wall)
	return ids

static func validate(data: Dictionary) -> Array[String]:
	var errors := validate_pixels(data)
	var references: Array = [data.default_hero, data.default_enemy]
	references.append_array(data.hero_sprites.values())
	references.append_array(data.enemy_sprites.values())
	for theme: Dictionary in data.themes.values():
		references.append_array(theme_references(theme))
	for base: String in data.get("animation", {}).get("walk_frames", {}):
		references.append(base)
		references.append_array(data.animation.walk_frames[base])
	for base: String in data.get("animation", {}).get("directional_sprites", {}):
		references.append(base)
		references.append_array(data.animation.directional_sprites[base].values())
	var effects: Dictionary = data.get("effects", {})
	var definitions: Dictionary = effects.get("definitions", {})
	for effect: Dictionary in definitions.values():
		references.append_array(effect.frames)
	for mapping: String in ["attacks", "skills", "enemies"]:
		for id: String in effects.get(mapping, {}).values():
			if not definitions.has(id):
				errors.append("Visuals: missing effect '%s'" % id)
	for id: String in references:
		if not data.sprites.has(id):
			errors.append("Visuals: missing sprite '%s'" % id)
	return errors

## Validate and normalize the local catalog before any texture creation.
## The local namespace may reuse IDs in other areas, never shared IDs.
static func validate_map(map: Dictionary, visual_data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var sprites: Dictionary = visual_data.get("sprites", {}).duplicate()
	var themes: Dictionary = visual_data.get("themes", {}).duplicate()
	if map.has("art"):
		var art: Dictionary = map.art
		errors.append_array(normalize_catalog(art))
		if not errors.is_empty():
			return errors
		errors.append_array(validate_pixels(art))
		for id: String in art.sprites:
			if sprites.has(id):
				errors.append("Visuals: local sprite '%s' collides with a shared sprite in %s" % [id, map.id])
			sprites[id] = true
		for id: String in art.get("themes", {}):
			if themes.has(id):
				errors.append("Visuals: local theme '%s' collides with a shared theme in %s" % [id, map.id])
			themes[id] = true
			for sprite: String in theme_references(art.themes[id]):
				if not sprites.has(sprite):
					errors.append("Visuals: unknown local theme sprite '%s' in %s" % [sprite, map.id])
	for portal: Dictionary in map.portals:
		if portal.has("sprite") and not sprites.has(portal.sprite):
			errors.append("Visuals: unknown portal sprite '%s' in %s" % [portal.sprite, map.id])
	for npc: Dictionary in map.get("npcs", []):
		if npc.has("sprite") and not sprites.has(npc.sprite):
			errors.append("Visuals: unknown NPC sprite '%s' in %s" % [npc.sprite, map.id])
	for shop: Dictionary in map.get("shops", []):
		if shop.has("sprite") and not sprites.has(shop.sprite):
			errors.append("Visuals: unknown shop sprite '%s' in %s" % [shop.sprite, map.id])
	for symbol: String in map.get("terrain", {}):
		for sprite: String in map.terrain[symbol].get("sprites", []):
			if not sprites.has(sprite):
				errors.append("Visuals: unknown terrain sprite '%s' in %s" % [sprite, map.id])
	for layer: String in map.get("layers", {}):
		var occupied: Dictionary = {}
		for cell: Dictionary in map.layers[layer]:
			var at := Vector2i(int(cell.x), int(cell.y))
			if at.y >= map.rows.size() or at.x >= map.rows[at.y].length() or occupied.has(at):
				errors.append("Visuals: invalid or duplicate layer cell in %s/%s" % [map.id, layer])
			occupied[at] = true
			if not sprites.has(cell.sprite):
				errors.append("Visuals: unknown layer sprite %s" % cell.sprite)
	if map.has("theme") and not themes.has(map.theme):
		errors.append("Visuals: unknown theme '%s'" % map.theme)
	return errors

static func validate_bindings(data: Dictionary, party: Dictionary, enemies: Array) -> Array[String]:
	var errors: Array[String] = []
	var classes: Dictionary = {}
	var skills: Dictionary = {}
	var appearances: Dictionary = {}
	for job: Dictionary in party.classes:
		classes[job.id] = true
		for skill: Dictionary in job.skills:
			skills[skill.id] = true
	for enemy: Dictionary in enemies:
		appearances[enemy.get("appearance", "slime")] = true
	var effects: Dictionary = data.get("effects", {})
	for pair: Array in [[data.hero_sprites, classes], [data.enemy_sprites, appearances], [effects.get("attacks", {}), classes], [effects.get("skills", {}), skills], [effects.get("enemies", {}), appearances]]:
		for key: String in pair[0]:
			if not pair[1].has(key):
				errors.append("Visuals: unknown binding '%s'" % key)
	return errors

func setup(data: Dictionary) -> void:
	definition = data
	textures.clear()
	clear_area()
	area_builds = 0
	if data.is_empty():
		return
	_build_textures(data, textures)

## Only the active map owns local GPU textures. No texture allocation on idle redraw.
func activate_map(map: Dictionary) -> void:
	if area_id == map.get("id", ""):
		return
	clear_area()
	area_id = map.get("id", "")
	if map.has("art"):
		_build_textures(map.art, area_textures)
		area_builds += 1

func clear_area() -> void:
	area_id = ""
	area_textures.clear()

func _build_textures(data: Dictionary, target: Dictionary) -> void:
	var colors := {".": Color(0, 0, 0, 0)}
	for token: String in data.palette:
		colors[token] = Color(data.palette[token])
	for id: String in data.sprites:
		var pixels: Array = data.sprites[id]
		var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		for y in 16:
			for x in 16:
				var token: String = pixels[y][x]
				img.set_pixel(x, y, colors[token])
		target[id] = ImageTexture.create_from_image(img)

func texture(id: String) -> Texture2D:
	return area_textures.get(id, textures.get(id))

func hero(class_id: String) -> Texture2D:
	return texture(hero_id(class_id))

func hero_id(class_id: String) -> String:
	return definition.get("hero_sprites", {}).get(class_id, definition.get("default_hero", ""))

func enemy(appearance: String) -> Texture2D:
	return texture(definition.get("enemy_sprites", {}).get(appearance, definition.get("default_enemy", "")))

func theme_for(map: Dictionary) -> Dictionary:
	var id: String = map.get("theme", "")
	return map.get("art", {}).get("themes", {}).get(id, definition.get("themes", {}).get(id, {}))
