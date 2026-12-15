extends SceneTree
## Capture an unaccelerated autopilot run without opening a window or using the speakers.
## godot --headless --path game --script ../tools/record_sound.gd -- --autopilot --wav=/tmp/round.wav

var recorder := AudioEffectRecord.new()
var path := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--wav="):
			path = arg.trim_prefix("--wav=")
	if not path.is_absolute_path() or not OS.get_cmdline_user_args().has("--autopilot") or Engine.time_scale != 1:
		push_error("Use --autopilot --wav=/absolute/path.wav at normal speed")
		quit(1)
		return
	var game: Node = load("res://main.tscn").instantiate()
	game.save_path = "user://audio_test.json"
	root.add_child(game)
	await physics_frame  # Let the sound module install its mix and limiter first.
	recorder.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, recorder)
	recorder.set_recording_active(true)


func _finalize() -> void:
	if not recorder.is_recording_active():
		return
	recorder.set_recording_active(false)
	var recording := recorder.get_recording()
	if recording and recording.save_to_wav(path) == OK:
		print("Recorded %.1f seconds in %s" % [recording.get_length(), path])
	else:
		push_error("Could not record " + path)
