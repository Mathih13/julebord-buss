extends Node
## Shared routing and station controls. Smoothing is in dB so speech releases gently.

const STEPS := [100, 70, 40, 15, 0]
const BUSES := {"Music": "Master", "Cues": "Master", "Speech": "Master", "Street": "Master",
	"Engine": "Street", "World": "Street", "Impacts": "Street"}

var config_path := "user://sound.cfg"
var config := ConfigFile.new()
var music := 0
var master := 0
var duck := 0.0
var hold := 0.0
var reverb: AudioEffectReverb
var feedback: Label
var label_time := 0.0
var music_bus: int
var motor_bus: int


func _ready() -> void:
	# The server is global. Reuse its buses if the scene is instantiated a second time.
	if AudioServer.get_bus_index("Street") < 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -2.0
		AudioServer.add_bus_effect(0, limiter)
		for title in BUSES:
			var index := AudioServer.bus_count
			AudioServer.add_bus()
			AudioServer.set_bus_name(index, title)
			AudioServer.set_bus_send(index, BUSES[title])
		reverb = AudioEffectReverb.new()
		reverb.predelay_msec = 43.0
		reverb.predelay_feedback = 0.27
		reverb.room_size = 0.78
		reverb.damping = 0.62
		reverb.wet = 0.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index("Street"), reverb)
	else:
		reverb = AudioServer.get_bus_effect(AudioServer.get_bus_index("Street"), 0)
	music_bus = AudioServer.get_bus_index("Music")
	motor_bus = AudioServer.get_bus_index("Engine")
	config.load(config_path)
	master = clampi(config.get_value("volume", "master", 0), 0, STEPS.size() - 1)
	music = clampi(config.get_value("volume", "music", 0), 0, STEPS.size() - 1)
	_apply()
	var layer := CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	feedback = Label.new()
	feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback.add_theme_font_size_override("font_size", 36)
	feedback.add_theme_constant_override("outline_size", 10)
	feedback.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	feedback.grow_horizontal = Control.GROW_DIRECTION_BOTH
	feedback.position.y = 16
	feedback.hide()
	layer.add_child(feedback)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_F2: master = (master + 1) % STEPS.size()
		KEY_F3: music = (music + 1) % STEPS.size()
		_: return
	_apply()
	config.set_value("volume", "master", master)
	config.set_value("volume", "music", music)
	if config.save(config_path) != OK:
		push_warning("Could not save audio settings.")
	feedback.text = "F2  Lyd %d %%     F3  Musikk %d %%" % [STEPS[master], STEPS[music]]
	feedback.show()
	label_time = 2.0
	get_viewport().set_input_as_handled()


func _apply() -> void:
	AudioServer.set_bus_mute(0, STEPS[master] == 0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxi(1, STEPS[master]) * 0.01))
	AudioServer.set_bus_mute(music_bus, STEPS[music] == 0)
	_update_duck()


func _update_duck() -> void:
	AudioServer.set_bus_volume_db(music_bus, linear_to_db(maxi(1, STEPS[music]) * 0.01) - duck)
	AudioServer.set_bus_volume_db(motor_bus, -duck * 0.6)


func accent(seconds := 0.25) -> void:
	hold = maxf(hold, seconds)


func tick(dt: float, tunnel: float, speaking: bool) -> void:
	if label_time > 0:
		label_time -= dt
		if label_time <= 0:
			feedback.hide()
	hold = maxf(0.0, hold - dt)
	var target := 7.0 if speaking else (4.0 if hold > 0 else 0.0)
	if duck != target:
		duck = move_toward(duck, target, dt * (130.0 if target > duck else 14.0))
		_update_duck()
	if not is_equal_approx(reverb.wet, tunnel * 0.47):
		reverb.wet = tunnel * 0.47
