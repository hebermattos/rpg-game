extends RefCounted
## Transient patrol state. Routes are package-defined; no node or renderer dependencies.

var map_id := ""
var actors: Array[Dictionary] = []

func sync(area: Dictionary, player: Vector2i) -> void:
	if map_id == area.id:
		return
	map_id = area.id
	actors.clear()
	for definition: Dictionary in area.get("npcs", []):
		var route: Array = definition.route
		# The party may load or arrive on a patrol tile. Start at another route cell.
		var index := 1 if _cell(route[0]) == player else 0
		actors.append({"definition": definition, "index": index, "direction": 1,
			"position": _cell(route[index])})

func at(cell: Vector2i) -> Dictionary:
	for actor: Dictionary in actors:
		if actor.position == cell:
			return actor
	return {}

func advance(player: Vector2i) -> bool:
	var changed := false
	for actor: Dictionary in actors:
		var route: Array = actor.definition.route
		var index := int(actor.index) + int(actor.direction)
		if index < 0 or index >= route.size():
			actor.direction = -int(actor.direction)
			index = int(actor.index) + int(actor.direction)
		var destination := _cell(route[index])
		if destination == player or not at(destination).is_empty():
			continue
		actor.index = index
		actor.position = destination
		changed = true
	return changed

static func _cell(point: Array) -> Vector2i:
	return Vector2i(int(point[0]), int(point[1]))
