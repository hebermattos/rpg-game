extends SceneTree
## Boot the configured main scene and verify that real playback objects are
## released across title, exploration, combat and ordinary scene teardown.

const AdventureView = preload("res://engine/adventure/adventure_view.gd")
const AudioTeardown = preload("res://tests/support/audio_teardown.gd")

var checks := 0
var failures := 0
var retired_playbacks: Array[WeakRef] = []
var retired_streams: Array[WeakRef] = []

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)

func _title_player(view: Node) -> AudioStreamPlayer:
	for child in view.get_children():
		if child is AudioStreamPlayer:
			return child
	return null

func _remember_playback(player: AudioStreamPlayer) -> void:
	check(is_instance_valid(player) and player.has_stream_playback(), "Music has a real stream playback")
	if is_instance_valid(player) and player.has_stream_playback():
		retired_playbacks.append(weakref(player.get_stream_playback()))

func _all_released(references: Array[WeakRef]) -> bool:
	for reference: WeakRef in references:
		if reference.get_ref() != null:
			return false
	return true

func _await_release(references: Array[WeakRef]) -> bool:
	var deadline := Time.get_ticks_msec() + 2000
	while not _all_released(references) and Time.get_ticks_msec() < deadline:
		await create_timer(0.025, true, false, true).timeout
	return _all_released(references)

func _run() -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene")
	if change_scene_to_file(path) != OK:
		check(false, "Configured entry scene loads")
		_finish()
		return
	await scene_changed
	var main := current_scene
	check(main.game_data.get("id") == "last_adventure", "Configured main scene loads the demo")
	if main.title_view == null:
		check(false, "Title view is mounted")
		_finish()
		return
	var cached_title: WeakRef
	for cycle in 3:
		var title_player := _title_player(main.title_view)
		check(title_player != null and title_player.playing, "Title music plays")
		if title_player == null:
			_finish()
			return
		_remember_playback(title_player)
		if cached_title == null:
			cached_title = weakref(title_player.stream)
		else:
			check(cached_title.get_ref() == title_player.stream, "Title reuses its bounded PCM cache")

		main._new_game()
		if main.language_view != null:
			main._select_language("en")
		main._party_confirmed(main.party_view.roster.snapshot())
		var view := main.active_view as AdventureView
		check(view != null and view.exploration_player != null and view.battle_player != null, "Exploration and combat players exist")
		if view == null or view.exploration_player == null or view.battle_player == null:
			_finish()
			return
		check(view.exploration_player.playing and not view.battle_player.playing, "Exploration starts without competing combat music")
		_remember_playback(view.exploration_player)
		retired_streams.append(weakref(view.exploration_player.stream))
		retired_streams.append(weakref(view.battle_player.stream))
		await create_timer(0.05).timeout

		view.state._start_battle("mire_slime")
		view._refresh()
		check(view.battle_player.playing and view.exploration_player.stream_paused, "Battle pauses exploration and plays its own track")
		_remember_playback(view.battle_player)
		await create_timer(0.05).timeout
		view.state.battle = null
		view._refresh()
		check(not view.battle_player.playing and not view.exploration_player.stream_paused, "Exploration resumes when combat ends")
		# Retire a paused exploration track and an active combat playback too.
		view.state._start_battle("mire_slime")
		view._refresh()
		_remember_playback(view.battle_player)
		main._open_title()
		await AudioTeardown.drain(self)
		check(await _await_release(retired_playbacks), "Retired playback references released after mixer updates")
		check(await _await_release(retired_streams), "Noncached exploration and battle PCM streams released")
		check(cached_title.get_ref() != null, "Only the reusable title PCM cache remains")

	var last_title := _title_player(main.title_view)
	_remember_playback(last_title)
	# Destroy the active scene before quitting, then wait for its audio thread.
	main.queue_free()
	await AudioTeardown.drain(self)
	check(await _await_release(retired_playbacks), "Final title playback released before shutdown")
	_finish()

func _finish() -> void:
	print("%d audio lifecycle checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
