extends RefCounted
## Encounter completion is map-local. Only dirty maps and a small read cache
## live in memory; a committed root can represent an arbitrarily large world.

const WorldStore = preload("res://engine/adventure/world_store.gd")
const CACHE_LIMIT := 4
var store: WorldStore
var root := ""
var dirty: Dictionary = {}
var cache: Dictionary = {}
var order: Array[String] = []
var revision := 0

func reset() -> void:
	store = null
	root = ""
	dirty.clear()
	cache.clear()
	order.clear()
	revision = 0

func attach(storage: WorldStore, hash: String) -> void:
	store = storage
	root = hash
	dirty.clear()
	cache.clear()
	order.clear()

func records_for(id: String) -> Variant:
	if dirty.has(id):
		return dirty[id]
	if cache.has(id):
		order.erase(id)
		order.append(id)
		return cache[id]
	var records: Array = []
	if store != null and not root.is_empty():
		var result := store.lookup(root, id)
		if not result.ok:
			return null
		records = result.records
	if order.size() >= CACHE_LIMIT:
		cache.erase(order.pop_front())
	order.append(id)
	cache[id] = records
	return records

func has_record(id: String, cell: String) -> bool:
	var records: Variant = records_for(id)
	# Fail closed if a previously verified object becomes unreadable.
	return records == null or cell in records

func mark(id: String, cell: String) -> bool:
	var records: Variant = records_for(id)
	if records == null:
		return false
	if cell in records:
		return true
	if records.size() >= WorldStore.MAX_RECORDS:
		return false
	if not dirty.has(id):
		dirty[id] = records.duplicate()
	dirty[id].append(cell)
	revision += 1
	return true

func checkpoint(storage: WorldStore) -> Dictionary:
	# Existing UI uses one save path per game; do not silently cross save slots.
	if store != null and not root.is_empty() and store.directory != storage.directory:
		return {"ok": false}
	return storage.update(root, dirty)

## Diagnostic/legacy snapshot export only, not the normal save or runtime path.
func all_keys() -> Array:
	var keys: Array = []
	if store != null:
		var collect := func(id: String, records: Array) -> bool:
			if not dirty.has(id):
				for cell: String in records:
					keys.append(id + ":" + cell)
			return true
		if not store.verify(root, collect):
			return []
	for id: String in dirty:
		for cell: String in dirty[id]:
			keys.append(id + ":" + cell)
	keys.sort()
	return keys
