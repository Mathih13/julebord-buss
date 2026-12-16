extends Node
## Plays the whole game with a gamepad: menus, team name, horn and rumble. Steering, gas, brake and
## drift are input actions in main.gd. The button pictures follow the device that was used last.

const Style := preload("res://hud/hud_style.gd")

signal changed  # The player moved between keyboard and gamepad. Redraw the button pictures.

const PUSHED := 0.6  # Stick position that counts as a step in a menu ...
const RELEASED := 0.35  # ... and where it counts as let go.
const FIRST_REPEAT := 0.38
const NEXT_REPEAT := 0.11
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZÆØÅ0123456789-! "
const STEPS := {JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT,
	JOY_BUTTON_DPAD_UP: Vector2i.UP, JOY_BUTTON_DPAD_DOWN: Vector2i.DOWN}
# Buttons are named by place: "a" is the lowest one on every gamepad.
const NAMES := {
	"xbox": {"a": "A", "b": "B", "x": "X", "y": "Y", "lt": "LT", "rt": "RT", "back": "View"},
	"sony": {"a": "#cross", "b": "#circle", "x": "#square", "y": "#triangle", "lt": "L2", "rt": "R2", "back": "Share"},
	"nintendo": {"a": "B", "b": "A", "x": "Y", "y": "X", "lt": "ZL", "rt": "ZR", "back": "−"},
}

var game: Node
var active := false
var device := 0
var family := "xbox"
var stick := Vector2i.ZERO  # Step the stick points at.
var held := Vector2i.ZERO
var repeat := 0.0


func setup(main: Node) -> void:
	game = main
	Input.joy_connection_changed.connect(_on_connection)
	if not Input.get_connected_joypads().is_empty():
		_use(Input.get_connected_joypads()[0])


func _on_connection(id: int, connected: bool) -> void:
	if connected:
		_use(id)
	elif active and id == device:
		_leave()


func _use(id: int) -> void:
	if active and id == device:
		return
	active = true
	device = id
	family = _family(Input.get_joy_name(id))
	changed.emit()


func _leave() -> void:
	active = false
	held = Vector2i.ZERO
	stick = Vector2i.ZERO
	changed.emit()


static func _family(title: String) -> String:
	var words := title.to_lower()
	for mark in ["ps3", "ps4", "ps5", "playstation", "dualshock", "dualsense", "sony"]:
		if words.contains(mark):
			return "sony"
	for mark in ["nintendo", "switch", "joy-con"]:
		if words.contains(mark):
			return "nintendo"
	return "xbox"


## A picture of a button, with the name it has on this gamepad.
func cap(button: String, height: float) -> Control:
	var words: String = NAMES[family][button]
	if words.begins_with("#"):
		return Style.keycap("", height, words.trim_prefix("#"))
	return Style.keycap(words, height)


func rumble(weak: float, strong: float, seconds: float) -> void:
	if active and not game.autopilot:
		Input.start_joy_vibration(device, weak, strong, seconds)


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if active and event.pressed:
			_leave()
		return
	var menu: bool = game.state in [game.State.NAME, game.State.SELECT, game.State.RESULTS]
	if event is InputEventJoypadMotion:
		if absf(event.axis_value) > PUSHED:
			_use(event.device)
		if event.axis == JOY_AXIS_LEFT_X or event.axis == JOY_AXIS_LEFT_Y:
			_move_stick(event)
	elif event is InputEventJoypadButton:
		if event.pressed:
			_use(event.device)
		if STEPS.has(event.button_index):
			_hold(STEPS[event.button_index] if event.pressed else Vector2i.ZERO)
		elif event.pressed:
			_press(event.button_index)
	else:
		return
	if menu:
		get_viewport().set_input_as_handled()  # Godot also moves the focus with the stick.


func _move_stick(event: InputEventJoypadMotion) -> void:
	var axis := 0 if event.axis == JOY_AXIS_LEFT_X else 1
	var now := stick
	if absf(event.axis_value) > PUSHED:
		now = Vector2i.ZERO
		now[axis] = signi(int(signf(event.axis_value)))
	elif absf(event.axis_value) < RELEASED and stick[axis] != 0:
		now = Vector2i.ZERO
	if now != stick:
		stick = now
		_hold(now)


func _hold(step: Vector2i) -> void:
	held = step
	repeat = FIRST_REPEAT
	if step != Vector2i.ZERO:
		_step(step)


func _process(dt: float) -> void:
	if held == Vector2i.ZERO or game.state != game.State.NAME:
		return
	repeat -= dt
	if repeat <= 0.0:
		repeat = NEXT_REPEAT
		if held.x <= 0:  # Letters and delete repeat. A new letter does not.
			_step(held)


func _step(step: Vector2i) -> void:
	if game.state == game.State.SELECT and step.x != 0:
		game._pick_vehicle(game.selected_vehicle + step.x)
	elif game.state == game.State.NAME:
		_spell(step)


## Up and down change the last letter, right adds one, and left deletes.
func _spell(step: Vector2i) -> void:
	var text: String = game.hud["name"].text
	if step.x < 0:
		text = text.left(-1)
	elif text.is_empty():
		text = "A"
	elif step.x > 0:
		text += "A"
	else:
		var at := LETTERS.find(text.right(1).to_upper())
		text = text.left(-1) + LETTERS[posmod(at + step.y, LETTERS.length())]
	_write(text)


func _write(text: String) -> void:
	var box: LineEdit = game.hud["name"]
	box.text = text.left(box.max_length)
	box.caret_column = box.text.length()
	game.audio.cue("move")


## A name that is not on the high score list, so two teams never share a score.
func _random_name() -> String:
	var taken: Array = game.high_scores.map(func(entry): return entry["team"])
	taken.append(game.hud["name"].text)
	var free: Array = game.chatter.jokes["teams"].filter(func(team): return not taken.has(team))
	return free.pick_random() if not free.is_empty() else "LAG %d" % randi_range(100, 999)


func _press(button: int) -> void:
	var states: Dictionary = game.State
	var yes := button == JOY_BUTTON_A or button == JOY_BUTTON_START
	match game.state:
		states.NAME:
			if button == JOY_BUTTON_X or (yes and game.hud["name"].text.strip_edges().is_empty()):
				_write(_random_name())
			elif yes:
				game._on_name_submitted(game.hud["name"].text)
			elif button == JOY_BUTTON_B:
				_spell(Vector2i.LEFT)
		states.SELECT:
			if yes:
				game._confirm_vehicle()
			elif button == JOY_BUTTON_B:
				game._leave_select()
		states.RESULTS:
			if yes:
				game._next_team()
		states.COUNTDOWN, states.PLAY:
			if button == JOY_BUTTON_BACK:
				game._abort_round()
			elif game.state == states.PLAY and button == JOY_BUTTON_X:
				game._honk()
			elif game.state == states.PLAY and button == JOY_BUTTON_Y:
				game._recover()
