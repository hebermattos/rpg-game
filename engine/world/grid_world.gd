extends RefCounted
## Deterministic grid exploration state, independent of input and rendering.

var rows: Array
var player: Vector2i
var treasure: Vector2i
var exit: Vector2i
var collected := false
var completed := false

static func validate_rows(map_rows: Array) -> Array[String]:
	var errors: Array[String] = []
	if map_rows.is_empty():
		return ["World: map is empty"]
	var width: int = map_rows[0].length()
	var counts := {"P": 0, "T": 0, "E": 0}
	for row: String in map_rows:
		if row.length() != width:
			errors.append("World: all rows must have equal length")
		for symbol: String in row:
			if counts.has(symbol):
				counts[symbol] += 1
	for symbol: String in counts:
		if counts[symbol] != 1:
			errors.append("World: expected exactly one '%s' tile" % symbol)
	return errors

func setup(map_rows: Array) -> void:
	rows = map_rows.duplicate()
	reset()

func reset() -> void:
	collected = false
	completed = false
	for y in rows.size():
		for x in rows[y].length():
			match rows[y][x]:
				"P": player = Vector2i(x, y)
				"T": treasure = Vector2i(x, y)
				"E": exit = Vector2i(x, y)

func tile_at(cell: Vector2i) -> String:
	if cell.y < 0 or cell.y >= rows.size() or cell.x < 0 or cell.x >= rows[cell.y].length():
		return "#"
	return rows[cell.y][cell.x]

func move(direction: Vector2i) -> bool:
	if completed or abs(direction.x) + abs(direction.y) != 1:
		return false
	var destination := player + direction
	if tile_at(destination) == "#":
		return false
	player = destination
	if player == treasure:
		collected = true
	if player == exit and collected:
		completed = true
	return true
