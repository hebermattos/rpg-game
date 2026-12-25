extends Control
## Static terrain is rebuilt only when map/event state changes; actor and camera updates are independent.

const PixelDrawing = preload("res://engine/presentation/pixel_drawing.gd")
const AdventureState = preload("res://engine/adventure/adventure_state.gd")
const PixelAtlas = preload("res://engine/presentation/pixel_atlas.gd")
const PixelMotion = preload("res://engine/presentation/pixel_motion.gd")
const UiSettings = preload("res://engine/presentation/ui_settings.gd")

var state: AdventureState
var atlas: PixelAtlas
var motion: PixelMotion
var ui: UiSettings
var terrain: Control
var actor_layer: Control
var foreground: Control
var tile_size := 40.0
var base_tile_size := 40.0
var player_position := Vector2.ZERO
var progress := 1.0
var facing := Vector2i.DOWN
var idle_clock := 0.0
var terrain_key := ""
var terrain_rebuilds := 0
var npc_visual_positions: Dictionary = {}
var npc_tween: Tween
var npc_render_map := ""

func setup(model: AdventureState, textures: PixelAtlas, animation: PixelMotion, settings: UiSettings) -> void:
	state = model
	atlas = textures
	motion = animation
	ui = settings
	ui.place(self, "map")
	base_tile_size = float(ui.metric("tile_size"))
	tile_size = base_tile_size
	clip_contents = true
	resized.connect(queue_redraw)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	terrain = Control.new()
	terrain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(terrain)
	terrain.draw.connect(_draw_terrain)
	actor_layer = Control.new()
	actor_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(actor_layer)
	actor_layer.draw.connect(_draw_actor)
	foreground = Control.new()
	foreground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(foreground)
	foreground.draw.connect(_draw_foreground)

func _draw() -> void:
	if ui != null:
		draw_rect(Rect2(Vector2.ZERO, size), ui.color("background"))

func camera_origin(position: Vector2) -> Vector2:
	var rows: Array = state.current_map().rows
	var dimensions := Vector2(rows[0].length(), rows.size()) * tile_size
	var desired := size * 0.5 - (position + Vector2(0.5, 0.5)) * tile_size
	for axis in 2:
		if dimensions[axis] <= size[axis]:
			desired[axis] = (size[axis] - dimensions[axis]) * 0.5
		else:
			desired[axis] = clampf(desired[axis], size[axis] - dimensions[axis], 0.0)
	return desired.round()

func update_frame(position: Vector2, walk_progress: float, direction: Vector2i, clock: float) -> void:
	if not visible:
		return
	atlas.activate_map(state.current_map())
	if npc_render_map != state.map_id:
		_clear_npc_motion()
		npc_render_map = state.map_id
	player_position = position
	progress = walk_progress
	facing = direction
	idle_clock = clock
	var rows: Array = state.current_map().rows
	# Cover the viewport on compact maps where practical, but bound zoom in tiny rooms.
	var grid_size := Vector2(rows[0].length(), rows.size())
	var desired_tile := base_tile_size
	if ui.fullscreen_exploration:
		var cover_tile := ceilf(maxf(size.x / grid_size.x, size.y / grid_size.y))
		var max_tile := base_tile_size * float(ui.metric("fullscreen_zoom_limit")) / 100.0
		desired_tile = clampf(cover_tile, base_tile_size, max_tile)
	if not is_equal_approx(desired_tile, tile_size):
		tile_size = desired_tile
		invalidate()
	var dimensions := grid_size * tile_size
	terrain.size = dimensions
	actor_layer.size = dimensions
	terrain.position = camera_origin(position)
	actor_layer.position = terrain.position
	foreground.position = terrain.position
	foreground.size = dimensions
	# Map IDs, tiles and theme are immutable during an adventure; fixed encounter removal changes this key.
	var key := state.map_id + ":" + str(state.world_progress.revision)
	if key != terrain_key:
		terrain_key = key
		terrain_rebuilds += 1
		terrain.queue_redraw()
		foreground.queue_redraw()
	actor_layer.queue_redraw()

func invalidate() -> void:
	terrain_key = ""
	_clear_npc_motion()

func _encounter_appearance(cell: Vector2i) -> String:
	for encounter: Dictionary in state.current_map().encounters:
		if Vector2i(int(encounter.x), int(encounter.y)) == cell:
			return state.enemies[encounter.enemy].get("appearance", "slime")
	return "slime"

## Stable coordinate hashing avoids visible diagonal repetition without random state.
func _variant_index(cell: Vector2i, count: int) -> int:
	var mixed := (cell.x * 73856093) ^ (cell.y * 19349663)
	return posmod(mixed ^ (mixed >> 13), count)


func _draw_terrain() -> void:
	if not state.has_active_map():
		return
	var rows: Array = state.current_map().rows
	var step := tile_size
	var origin := Vector2.ZERO
	var font := ui.typeface()
	var tile_theme := atlas.theme_for(state.current_map())
	var terrain_types: Dictionary = state.current_map().get("terrain", {})
	var portal_sprites: Dictionary = {}
	for event: Dictionary in state.current_map().portals:
		if event.has("sprite"):
			portal_sprites[Vector2i(int(event.x), int(event.y))] = event.sprite
	var shop_sprites: Dictionary = {}
	for event: Dictionary in state.current_map().get("shops", []):
		shop_sprites[Vector2i(int(event.x), int(event.y))] = event.get("sprite", "")
	var ground: Dictionary = {}
	for entry: Dictionary in state.current_map().get("layers", {}).get("ground", []):
		ground[Vector2i(int(entry.x), int(entry.y))] = entry.sprite
	for y in rows.size():
		for x in rows[y].length():
			var cell := Vector2i(x, y)
			var pos := origin + Vector2(cell) * step
			var tile := Rect2(pos, Vector2.ONE * step)
			var symbol: String = rows[y][x]
			if terrain_types.has(symbol):
				var definition: Dictionary = terrain_types[symbol]
				var full_tile := Rect2(pos, Vector2.ONE * step)
				terrain.draw_rect(full_tile, Color(definition.color))
				var sprites: Array = definition.get("sprites", [])
				if not sprites.is_empty():
					var sprite: String = sprites[_variant_index(cell, sprites.size())]
					_draw_map_sprite(atlas.texture(sprite), full_tile)
				if ground.has(cell):
					_draw_map_sprite(atlas.texture(ground[cell]), full_tile)
				continue
			if not tile_theme.is_empty():
				var floor_id: String = tile_theme.floor[_variant_index(cell, tile_theme.floor.size())]
				_draw_map_sprite(atlas.texture(floor_id), tile)
				if ground.has(cell):
					_draw_map_sprite(atlas.texture(ground[cell]), tile)
				if symbol == "#":
					var interior: bool = x > 0 and y > 0 and x < rows[y].length() - 1 and y < rows.size() - 1
					var wall_id: String = tile_theme.get("interior_wall", tile_theme.wall) if interior else tile_theme.wall
					_draw_map_sprite(atlas.texture(wall_id), tile)
				elif symbol == "D":
					_draw_map_sprite(atlas.texture(portal_sprites.get(cell, tile_theme.portal)), tile)
				elif symbol == "H":
					_draw_map_sprite(atlas.texture(tile_theme.healer), tile)
				elif symbol == "S":
					_draw_shop_npc(tile, shop_sprites.get(cell, ""))
				elif symbol == "M" and not state.encounter_defeated(state.map_id, x, y):
					var enemy_texture := atlas.enemy(_encounter_appearance(cell))
					if enemy_texture != null:
						_draw_map_sprite(enemy_texture, tile)
					else:
						terrain.draw_circle(pos + Vector2.ONE * step * 0.5, step * 0.35, Color("#b5d967"))
				continue
			terrain.draw_rect(tile, ui.color("wall") if symbol == "#" else ui.color("floor"))
			if symbol == "#":
				terrain.draw_rect(Rect2(pos + Vector2(2, 2), Vector2(step - 5, 3)), Color("#68806a"))
			elif symbol == "D":
				var portal_texture := atlas.texture(portal_sprites.get(cell, ""))
				if portal_texture != null:
					_draw_map_sprite(portal_texture, tile)
				else:
					terrain.draw_rect(tile.grow(-step * 0.14), Color("#b68b54"))
					terrain.draw_string(font, pos + Vector2(step * 0.18, step * 0.76), "↕", HORIZONTAL_ALIGNMENT_LEFT, -1, int(step * 0.7), ui.color("background"))
			elif symbol == "H":
				terrain.draw_rect(tile.grow(-step * 0.1), Color("#e4e9df"))
				terrain.draw_rect(Rect2(pos + Vector2(step * 0.38, step * 0.20), Vector2(step * 0.18, step * 0.60)), Color("#bd5656"))
				terrain.draw_rect(Rect2(pos + Vector2(step * 0.17, step * 0.41), Vector2(step * 0.60, step * 0.18)), Color("#bd5656"))
			elif symbol == "S":
				_draw_shop_npc(tile, shop_sprites.get(cell, ""))
			elif symbol == "M" and not state.encounter_defeated(state.map_id, x, y):
				terrain.draw_circle(pos + Vector2.ONE * step * 0.5, step * 0.35, Color("#b5d967"))
	_draw_layer(terrain, "objects")
	for event: Dictionary in state.current_map().portals:
		var pos := origin + Vector2(int(event.x), int(event.y)) * step
		var target: String = state.map_for(event.target_map).get("name", event.target_map)
		terrain.draw_string(font, pos + Vector2(0, -3), target, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.font("portal"), ui.color("accent"))


func _draw_layer(canvas: Control, layer: String) -> void:
	for entry: Dictionary in state.current_map().get("layers", {}).get(layer, []):
		var at := Vector2(float(entry.x), float(entry.y)) * tile_size
		PixelDrawing.sprite(canvas, atlas.texture(entry.sprite), Rect2(at, Vector2.ONE * tile_size))

func _draw_foreground() -> void:
	if state.has_active_map():
		_draw_layer(foreground, "foreground")

func _draw_actor() -> void:
	if not state.has_active_map():
		return
	for npc: Dictionary in state.active_npcs():
		var cell: Vector2 = npc_visual_positions.get(npc.definition.id, Vector2(npc.position))
		var npc_tile := Rect2((cell * tile_size).round(), Vector2.ONE * tile_size)
		_draw_actor_shadow(actor_layer, npc_tile)
		var texture := atlas.texture(npc.definition.get("sprite", ""))
		if texture != null:
			PixelDrawing.sprite(actor_layer, texture, npc_tile)
		else:
			actor_layer.draw_rect(Rect2(npc_tile.position + Vector2(0.26, 0.42) * tile_size, Vector2(0.48, 0.43) * tile_size), ui.color("accent"))
			actor_layer.draw_circle(npc_tile.position + Vector2(0.5, 0.30) * tile_size, tile_size * 0.19, ui.color("text"))
	var destination := Rect2((player_position * tile_size).round(), Vector2.ONE * tile_size)
	if not atlas.theme_for(state.current_map()).is_empty() and atlas.hero(state.members[0].class_id) != null:
		var base := motion.facing_sprite(atlas.hero_id(state.members[0].class_id), facing)
		var sprite := motion.walk_sprite(base, progress) if progress < 1.0 else base
		_draw_actor_shadow(actor_layer, destination)
		PixelDrawing.pose(actor_layer, atlas.texture(sprite), destination, motion.pose("walk", progress) if progress < 1.0 else motion.idle_pose(idle_clock), 1, facing == Vector2i.LEFT)
	else:
		actor_layer.draw_rect(destination.grow(-tile_size * 0.25), Color("#d7e9ff"))
		actor_layer.draw_rect(Rect2(destination.position + Vector2(tile_size * 0.32, tile_size * 0.30), Vector2(tile_size * 0.35, tile_size * 0.15)), Color("#283a50"))

func _draw_actor_shadow(canvas: Control, destination: Rect2) -> void:
	var step := destination.size.x
	canvas.draw_set_transform(destination.position + Vector2(step * 0.5, step * 0.82), 0.0, Vector2(1.0, 0.35))
	canvas.draw_circle(Vector2.ZERO, step * 0.28, Color(0.0, 0.0, 0.0, 0.28))
	canvas.draw_set_transform(Vector2.ZERO)


func _draw_map_sprite(texture: Texture2D, destination: Rect2) -> void:
	PixelDrawing.sprite(terrain, texture, destination)

## Configured merchant artwork, or a visible neutral NPC when a pack has no sprite.
func _draw_shop_npc(tile: Rect2, sprite: String) -> void:
	_draw_actor_shadow(terrain, tile)
	var texture := atlas.texture(sprite)
	if texture != null:
		_draw_map_sprite(texture, tile)
		return
	var step := tile.size.x
	var origin := tile.position
	terrain.draw_rect(Rect2(origin + Vector2(0.26, 0.42) * step, Vector2(0.48, 0.43) * step), ui.color("accent"))
	terrain.draw_circle(origin + Vector2(0.5, 0.30) * step, step * 0.19, ui.color("text"))

## Interpolate transient patrol steps without rebuilding static terrain.
func animate_npcs(previous: Dictionary, duration: float) -> void:
	_clear_npc_motion()
	if duration <= 0.0 or npc_render_map != state.map_id:
		return
	var destinations: Dictionary = {}
	for actor: Dictionary in state.active_npcs():
		var id: String = actor.definition.id
		var target := Vector2(actor.position)
		if previous.has(id) and previous[id] != target:
			destinations[id] = target
			npc_visual_positions[id] = previous[id]
	if destinations.is_empty():
		return
	npc_tween = create_tween()
	npc_tween.tween_method(func(fraction: float) -> void:
		for id: String in destinations:
			npc_visual_positions[id] = Vector2(previous[id]).lerp(destinations[id], fraction)
		if visible:
			actor_layer.queue_redraw()
	, 0.0, 1.0, duration)
	npc_tween.finished.connect(func() -> void:
		npc_visual_positions.clear()
		actor_layer.queue_redraw()
	)

func _clear_npc_motion() -> void:
	if npc_tween != null and npc_tween.is_running():
		npc_tween.kill()
	npc_visual_positions.clear()
