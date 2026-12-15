extends SceneTree
## godot --headless --path game --script res://audio/test_audio.gd
## Exercise the real action bindings and mix. No station settings or scores are written.

const SETTINGS := "user://audio_test.cfg"


func _initialize() -> void:
	var game: Node = load("res://main.tscn").instantiate()
	game.save_path = "user://audio_test.json"
	root.add_child(game)
	await physics_frame
	var sound: Node = game.audio
	assert(sound.active)
	for clip in ["pass", "express", "warning", "luggage", "sled"]:
		sound.cue(clip)
		assert(sound.effects.any(func(player): return player.playing and player.stream == sound.clips[clip]))
	for stop in game.stops:
		assert(sound.clips.has(sound.station_names[stop.name]), stop.name)
	for clip in ["menu", "drive", "hurry", "city", "wind", "crowd"]:
		assert(sound.clips[clip].loop, clip)
	for clip in ["motor0", "motor1", "motor2", "load0", "load1", "load2", "tyre", "charge",
			"road", "snow", "jet", "traffic", "scrape"]:
		assert(sound.clips[clip].loop_mode == AudioStreamWAV.LOOP_FORWARD, clip)
	sound.mix.config_path = SETTINGS
	sound.mix.music = 0
	sound.mix.master = 0
	for i in 4:
		_key(KEY_F3)
	await process_frame
	assert(AudioServer.is_bus_mute(sound.mix.music_bus))
	_key(KEY_F2)
	await process_frame
	assert(sound.mix.master == 1 and sound.mix.feedback.visible)
	var restored := preload("res://audio/mixer.gd").new()
	restored.config_path = SETTINGS
	root.add_child(restored)
	assert(restored.master == 1 and restored.music == 4)
	restored.free()
	DirAccess.remove_absolute(SETTINGS)

	game._on_name_submitted("Test")
	game._confirm_vehicle()
	while game.state != game.State.PLAY:
		await physics_frame
	for i in 60:
		await physics_frame
	Input.action_press("gass")
	for i in 49:
		await physics_frame
	_key(KEY_H)
	await physics_frame
	assert(sound.effects.any(func(p): return p.playing and p.stream == sound.clips.horn0))
	for i in 35:
		await physics_frame
	Input.action_press("venstre", 0.44)
	Input.action_press("handbrems")
	for i in 7:
		await physics_frame
	Input.action_release("venstre")
	Input.action_press("hoyre")
	var levels := []
	for i in 103:
		await physics_frame
		if sound.charge > 0 and not levels.has(sound.charge):
			levels.append(sound.charge)
	assert(levels == [1, 2, 3], str(levels))
	Input.action_release("handbrems")
	Input.action_release("hoyre")
	Input.action_release("gass")
	for i in 3:
		await physics_frame
	assert(game.bus.boost_left > 0 and game.rules.turbo_chain == 1)
	game.rules.time_left = 29.0
	await physics_frame
	assert(sound.urgent and sound.loops.hurry.player.playing)
	game._abort_round()
	for i in 100:
		await physics_frame
	assert(not sound.loops.hurry.player.playing)
	assert(not sound.loops.motor0.player.playing)
	assert(sound.loops.menu.player.playing)
	sound.shutdown()
	await create_timer(0.08).timeout
	print("audio ok")
	quit()


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
