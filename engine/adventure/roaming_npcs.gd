extends RefCounted
## Transient NPC movement. New NPCs wander from a configured spawn; legacy routes remain supported.

const MapRules = preload("res://engine/adventure/map_rules.gd")
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
var map_id := ""
var actors: Array[Dictionary] = []
var area: Dictionary = {}
var pending_spawns: Array[Dictionary] = []
var reserved: Dictionary = {}
var rng := RandomNumberGenerator.new()

func initialize(seed_value: int = -1) -> void:
	if seed_value == -1:
		rng.randomize()
	else:
		rng.seed = seed_value

## NPC movement never triggers exits, encounters or service events.
static func can_roam(map: Dictionary, cell: Vector2i) -> bool:
	return MapRules.can_roam(map, cell)

static func neighbors(map: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for direction in DIRECTIONS:
		var destination := cell + direction
		if can_roam(map, destination):
			result.append(destination)
	return result

func sync(map: Dictionary, player: Vector2i) -> void:
	if map_id == map.id:
		_retry_spawns(player)
		return
	map_id = map.id
	area = map
	actors.clear()
	reserved.clear()
	pending_spawns.clear()
	for definition: Dictionary in area.get("npcs", []):
		for point: Array in ([definition.spawn] if definition.has("spawn") else definition.route):
			reserved[_cell(point)] = true
	for definition: Dictionary in area.get("npcs", []):
		if definition.has("spawn"):
			if not _spawn_wanderer(definition, player):
				pending_spawns.append(definition)
		else:
			var route: Array = definition.route
			var index := 1 if _cell(route[0]) == player else 0
			actors.append({"definition": definition, "index": index, "direction": 1, "position": _cell(route[index])})

func _spawn_wanderer(definition: Dictionary, player: Vector2i) -> bool:
	var position := _cell(definition.spawn)
	if position == player or not at(position).is_empty():
		position = _free_spawn(position, player)
	if position == Vector2i(-1, -1):
		return false
	actors.append({"definition": definition, "position": position})
	return true

func _retry_spawns(player: Vector2i) -> void:
	for i in range(pending_spawns.size() - 1, -1, -1):
		if _spawn_wanderer(pending_spawns[i], player):
			pending_spawns.remove_at(i)

## On load/arrival, relocate an NPC sharing the player's tile to the nearest
## reachable unclaimed cell. The search is bounded by the map dimensions.
func _free_spawn(start: Vector2i, player: Vector2i) -> Vector2i:
	var seen := {start: true}
	var pending: Array[Vector2i] = [start]
	var cursor := 0
	while cursor < pending.size():
		var cell := pending[cursor]
		cursor += 1
		for next in neighbors(area, cell):
			if seen.has(next):
				continue
			seen[next] = true
			if next != player and not reserved.has(next) and at(next).is_empty():
				return next
			pending.append(next)
	return Vector2i(-1, -1)

func at(cell: Vector2i) -> Dictionary:
	for actor: Dictionary in actors:
		if actor.position == cell:
			return actor
	return {}

func advance(player: Vector2i) -> bool:
	var changed := false
	# Rebuild once per tick, then update incrementally as actors move. This
	# preserves sequential movement and accepts restored/external positions.
	var occupied: Dictionary = {}
	for actor: Dictionary in actors:
		occupied[actor.position] = true
	for actor: Dictionary in actors:
		if actor.definition.has("spawn"):
			var choices: Array[Vector2i] = []
			for destination in neighbors(area, actor.position):
				if destination != player and not occupied.has(destination):
					choices.append(destination)
			if not choices.is_empty():
				occupied.erase(actor.position)
				actor.position = choices[rng.randi_range(0, choices.size() - 1)]
				occupied[actor.position] = true
				changed = true
		else:
			var route: Array = actor.definition.route
			var index := int(actor.index) + int(actor.direction)
			if index < 0 or index >= route.size():
				actor.direction = -int(actor.direction)
				index = int(actor.index) + int(actor.direction)
			var destination := _cell(route[index])
			if destination == player or occupied.has(destination):
				continue
			occupied.erase(actor.position)
			actor.index = index
			actor.position = destination
			occupied[destination] = true
			changed = true
	return changed

static func _cell(point: Array) -> Vector2i:
	return Vector2i(int(point[0]), int(point[1]))
