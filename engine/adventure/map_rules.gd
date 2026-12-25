extends RefCounted
## Shared terrain and boundary rules for exploration, validation and NPC movement.

static func tile_in(rows: Array, at: Vector2i) -> String:
	if at.y < 0 or at.y >= rows.size() or at.x < 0 or at.x >= rows[at.y].length():
		return "#"
	return rows[at.y][at.x]

## Ordinary traversable terrain accepts arrival/save positions; event tiles are separate.
static func is_ground(map: Dictionary, symbol: String) -> bool:
	return symbol in [".", "P"] or bool(map.get("terrain", {}).get(symbol, {}).get("walkable", false))

static func is_walkable(map: Dictionary, symbol: String) -> bool:
	return is_ground(map, symbol) or symbol in ["D", "H", "M", "S"]

static func allows_encounters(map: Dictionary, symbol: String) -> bool:
	return symbol in [".", "P"] or (is_ground(map, symbol) and bool(map.get("terrain", {}).get(symbol, {}).get("encounters", false)))

static func is_edge(rows: Array, cell: Vector2i) -> bool:
	return cell.x == 0 or cell.y == 0 or cell.y == rows.size() - 1 or cell.x == rows[cell.y].length() - 1

static func can_roam(map: Dictionary, cell: Vector2i) -> bool:
	var symbol := tile_in(map.rows, cell)
	if symbol in ["#", "P", "D", "H", "M", "S"]:
		return false
	return is_ground(map, symbol) and not (map.has("edge_exit") and is_edge(map.rows, cell))
