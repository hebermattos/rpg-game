extends RefCounted
## Integration tests use the same real-time audio drain as explicit game exit.

const AudioShutdown = preload("res://engine/presentation/audio_shutdown.gd")

static func drain(tree: SceneTree) -> void:
	await AudioShutdown.drain(tree)
