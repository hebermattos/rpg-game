extends SceneTree

const Loader = preload("res://engine/content/manifest_loader.gd")
const World = preload("res://engine/world/grid_world.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	var data := Loader.load_manifest("res://games/demo/game.json")
	if not data.ok:
		printerr(data.errors)
		quit(1)
		return
	var world := World.new()
	world.setup(data.data.modules.world.rows)
	check(world.player == Vector2i(1, 1), "spawn")
	check(not world.move(Vector2i.UP), "wall collision")
	check(not world.move(Vector2i(1, 1)), "no diagonal movement")
	check(world.move(Vector2i.RIGHT), "floor movement")
	check(world.player == Vector2i(2, 1), "position updated")
	world.reset()
	check(world.player == Vector2i(1, 1), "reset spawn")
	for direction: Vector2i in [Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.RIGHT,
		Vector2i.DOWN, Vector2i.DOWN, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.RIGHT,
		Vector2i.UP, Vector2i.UP, Vector2i.RIGHT, Vector2i.RIGHT]:
		check(world.move(direction), "solution step to relic")
	check(world.collected and not world.completed, "collect relic")
	for direction: Vector2i in [Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.DOWN,
		Vector2i.DOWN, Vector2i.DOWN, Vector2i.DOWN]:
		check(world.move(direction), "solution step to exit")
	check(world.completed, "quest completed")
	check(not world.move(Vector2i.LEFT), "completed world frozen")
	world.reset()
	check(not world.collected and not world.completed, "quest reset")
	world.setup(["#####", "#PET#", "#####"])
	check(world.move(Vector2i.RIGHT) and not world.completed, "exit locked until relic")
	check(world.move(Vector2i.RIGHT) and world.collected, "collect after visiting exit")
	check(world.move(Vector2i.LEFT) and world.completed, "alternate map completion")
	check(not World.validate_rows(["###", "#PTE", "###"]).is_empty(), "reject uneven map")
	check(not World.validate_rows(["###", "#P#", "###"]).is_empty(), "reject missing objective")
	print("%d world checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)
