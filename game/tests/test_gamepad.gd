extends SceneTree
## Plays from the title to the next team with gamepad events only. Run:
## godot --headless --path game --script res://tests/test_gamepad.gd

const SAVE := "user://test_gamepad.json"
const PAD := 1  # Not the first device: every gamepad must work.

var main: Node


func _initialize() -> void:
	DirAccess.remove_absolute(SAVE)
	main = load("res://main.tscn").instantiate()
	main.save_path = SAVE
	root.add_child(main)
	await physics_frame

	var box: LineEdit = main.hud["name"]
	await _tap(JOY_BUTTON_DPAD_UP)
	assert(main.pad.active and main.pad.device == PAD and box.text == "A")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	assert(box.text == "B")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_DPAD_UP)
	await _tap(JOY_BUTTON_DPAD_UP)
	assert(box.text == "B!", box.text)
	await _tap(JOY_BUTTON_B)
	await _tap(JOY_BUTTON_DPAD_LEFT)
	assert(box.text == "" and main.state == main.State.NAME)
	await _tap(JOY_BUTTON_A)
	assert(box.text in main.chatter.jokes["teams"] and main.state == main.State.NAME, "an empty name becomes a random one")
	var team: String = box.text
	await _tap(JOY_BUTTON_A)
	assert(main.state == main.State.SELECT and main.team == team, "one press is one step")

	for value in [0.3, 0.7, 0.9, 1.0, 0.8]:  # A stick sends many events for one push.
		_stick(value)
		await physics_frame
	assert(main.selected_vehicle == 1, "one push picks one vehicle")
	_stick(0.0)
	await _tap(JOY_BUTTON_B)
	assert(main.state == main.State.NAME)
	await _tap(JOY_BUTTON_X)
	await _tap(JOY_BUTTON_START)
	assert(main.state == main.State.SELECT)
	await _tap(JOY_BUTTON_A)
	assert(main.state == main.State.COUNTDOWN)
	while main.state != main.State.PLAY:
		await physics_frame

	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	for i in 120:
		await physics_frame
	assert(main.bus.throttle == 1.0 and main.bus.speed > 10.0, "the trigger is the gas")
	_stick(-1.0)
	_button(JOY_BUTTON_A, true)
	for i in 5:
		await physics_frame
	assert(main.bus.steer == -1.0 and main.bus.drifting, "stick and A drift")
	_button(JOY_BUTTON_A, false)
	_stick(0.0)
	_button(JOY_BUTTON_DPAD_RIGHT, true)
	for i in 3:
		await physics_frame
	assert(main.bus.steer == 1.0 and not main.bus.handbrake)
	_button(JOY_BUTTON_DPAD_RIGHT, false)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await physics_frame
	await physics_frame
	assert(main.bus.throttle == -1.0)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _tap(JOY_BUTTON_X)
	assert(main.audio.effects.any(func(p): return p.playing and p.stream == main.audio.clips.horn1), "X is the horn")
	main.bus.global_position += Vector3(30, 0, 30)
	await _tap(JOY_BUTTON_Y)
	assert(main.bus.global_position.distance_to(main.curve.get_closest_point(main.bus.global_position)) < 1.5, "Y is back on the road")

	main.rules.time_left = 0.01
	await physics_frame
	await physics_frame
	assert(main.state == main.State.RESULTS)
	await _tap(JOY_BUTTON_A)
	assert(main.state == main.State.RESULTS, "a late drift press does not skip the results")
	for i in 100:
		await physics_frame
	await _tap(JOY_BUTTON_A)
	assert(main.state == main.State.NAME and box.text == "", "A goes on to the next team")

	await _tap(JOY_BUTTON_A)
	await _tap(JOY_BUTTON_A)
	await _tap(JOY_BUTTON_A)
	await _tap(JOY_BUTTON_BACK)
	assert(main.state == main.State.NAME, "View leaves the round")
	var key := InputEventKey.new()
	key.keycode = KEY_B
	key.physical_keycode = KEY_B
	key.pressed = true
	Input.parse_input_event(key)
	await physics_frame
	await physics_frame
	assert(not main.pad.active, "a key brings back the keyboard help")
	assert(main.pad._family("PS5 Controller") == "sony" and main.pad._family("Xbox Series X Controller") == "xbox"
		and main.pad._family("Nintendo Switch Pro Controller") == "nintendo")

	main.audio.shutdown()
	main.queue_free()
	await create_timer(0.3).timeout
	DirAccess.remove_absolute(SAVE)
	print("gamepad ok")
	quit()


func _tap(button: JoyButton) -> void:
	_button(button, true)
	await physics_frame
	await physics_frame
	_button(button, false)
	await physics_frame


func _button(button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = button
	event.pressed = down
	event.pressure = 1.0 if down else 0.0
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _stick(value: float) -> void:
	_axis(JOY_AXIS_LEFT_X, value)


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()
