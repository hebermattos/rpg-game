extends RefCounted
## AudioServer retires stopped playbacks asynchronously on its mixer thread.
## Give the real mixer time to retire them after queued scene destruction.
## This does not suppress ObjectDB warnings; CI still fails if any are emitted.

static func drain(tree: SceneTree) -> void:
	await tree.process_frame
	await tree.process_frame
	# Frame delta can include an entire synchronous integration test, so a
	# single SceneTreeTimer timeout does not guarantee real mixer time.
	var deadline := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < deadline:
		await tree.create_timer(0.025, true, false, true).timeout
