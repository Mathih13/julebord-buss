extends Node
## SOUND module. main.gd sends discrete events, the continuous layers read game state.

const ENABLED := true
const Mixer := preload("res://audio/mixer.gd")
const ROOT := "res://assets/sounds/"
const MUSIC := ["menu", "drive", "hurry"]
const CHARGE := ["", "blue", "orange", "pink"]
const CALLS := {"waiting": "wait", "missed": "miss", "crash": "ouch"}
const GEARS := [12.0, 23.0, 34.0]

var active := ENABLED and not OS.get_cmdline_user_args().has("--sound-off")
var mix: Mixer
var game: Node
var bus: Bus
var clips := {}
var loops := {}
var effects: Array[AudioStreamPlayer] = []
var speech: AudioStreamPlayer
var traffic: AudioStreamPlayer3D
var crowd: AudioStreamPlayer3D
var flying: AudioStreamPlayer3D
var launched: Node3D
var random := RandomNumberGenerator.new()
var last_state := -1
var selected := 0
var idle := 0.0
var urgent := false
var rpm := 0.63
var gear := 0
var braking := false
var brake_wait := 0.0
var charge := 0
var in_bank := false
var announced := {}
var station_names: Dictionary
var voice_wait := 0.0
var tally_left := 0
var tally_note := 0
var tally_timer := 0.0
var reply := ""
var nearby := 0.0
var passing := {}


func _ready() -> void:
	if not active:
		return
	mix = Mixer.new()
	add_child(mix)
	get_window().close_requested.connect(shutdown)
	game = get_parent()
	bus = game.bus
	random.randomize()
	station_names = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "voice/index.json"))
	for folder in ["", "voice/"]:
		for file in ResourceLoader.list_directory(ROOT + folder):
			if file.ends_with(".wav") or file.ends_with(".ogg"):
				clips[file.get_basename()] = load(ROOT + folder + file)
	for i in 12:
		effects.append(_player("Cues"))
	speech = _player("Speech")
	traffic = _spatial("traffic", 70.0, 10.0, -11.0)
	crowd = _spatial("crowd", 58.0, 16.0, -14.0)
	flying = _spatial("flyby", 90.0, 16.0, -10.0)
	_music("menu")


func shutdown() -> void:
	# Give the mixer the last frame to release active playback resources.
	active = false
	for player in get_children():
		if player is AudioStreamPlayer or player is AudioStreamPlayer3D:
			player.stop()


func _player(channel: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = channel
	add_child(player)
	return player


func _spatial(sound: String, distance: float, radius: float, db: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = "World"
	player.stream = clips[sound]
	player.max_distance = distance
	player.max_db = 0
	player.unit_size = radius
	player.volume_db = db
	add_child(player)
	return player


func _music(track: String) -> void:
	for name in MUSIC:
		if name == track:
			_layer(name, -12.0 if name == "menu" else -10.0, 1.0, 0.02, "Music")
		elif loops.has(name):
			loops[name].target = 0.0


# A layer has a persistent player but no active stream when faded out.
func _layer(sound: String, db: float, pitch: float, dt: float, channel := "Engine") -> void:
	if not loops.has(sound):
		if db <= -70.0:
			return
		var player := _player(channel)
		player.stream = clips[sound]
		player.volume_linear = 0.0
		loops[sound] = {"player": player, "target": 0.0}
	var entry: Dictionary = loops[sound]
	entry.target = db_to_linear(db) if db > -70.0 else 0.0
	var player: AudioStreamPlayer = entry.player
	if entry.target > 0 and not player.playing:
		player.play()
	player.pitch_scale = pitch
	if channel != "Music":
		_fade(entry, dt * 21.0)


func _fade(entry: Dictionary, weight: float) -> void:
	var player: AudioStreamPlayer = entry.player
	if not player.playing:
		return
	player.volume_linear = lerpf(player.volume_linear, entry.target, minf(weight, 1.0))
	if entry.target == 0 and player.volume_linear < 0.0007:
		player.stop()


func _hit(sound: String, db := -6.0, pitch := 1.0, channel := "Cues") -> void:
	for player in effects:
		if not player.playing:
			player.stream = clips[sound]
			player.bus = channel
			player.volume_db = db
			player.pitch_scale = pitch
			player.play()
			return


func _foley(sound: String, db := -6.0, pitch := 1.0) -> void:
	_hit(sound, db, pitch * random.randf_range(0.94, 1.06), "Impacts")


func cue(sound: String) -> void:
	if not active:
		return
	match sound:
		"horn":
			_foley("horn%d" % selected, -8.0)
			mix.accent(0.58)
		"crash", "land", "cone", "ramp", "nisse":
			_foley(sound, -4.0 if sound != "cone" else -8.0)
			if sound == "nisse":
				_voice("santa", true)
			mix.accent()
		"beep", "go", "bell", "clock", "coffee", "double":
			_hit(sound, -4.0)
			mix.accent()
		_:
			_hit(sound, -8.0)


func car(node: Node3D, rammed: bool) -> void:
	if not active:
		return
	_foley("ram" if rammed else "crash", -4.0)
	launched = node
	flying.global_position = node.global_position
	flying.play()
	mix.accent(0.35)


func turbo(result: Dictionary, perfect: bool) -> void:
	if not active:
		return
	_foley("boost", -3.0, 0.83 + 0.09 * result.level)
	if perfect:
		_hit("perfect", -5.0)
	if result.points > 0 and game.rules.turbo_chain > 1:
		_hit("chain", -9.0, 1.0 if game.rules.turbo_chain == 2 else 1.122)
	mix.accent(0.43)


func board(count: int) -> void:
	if not active:
		return
	cue("bell")
	_foley("door", -10.0, bus.vehicle.pitch)
	tally_timer = 0.21
	tally_left = count
	tally_note = 0


func _tally(dt: float) -> void:
	if tally_left == 0:
		return
	tally_timer -= dt
	if tally_timer <= 0:
		tally_timer += 0.067
		tally_left -= 1
		var streak: int = game.rules.streak
		_hit("coin", -14.0, pow(2.0, (tally_note + streak - 5) / 12.0))
		tally_note += 1
		if tally_left == 0:
			_foley("cheer", -17.0 + streak)
			if streak >= 2:
				_hit("streak", -14.0 + streak, pow(2.0, (streak - 3) / 12.0))
			if reply != "":
				_voice(reply)
				reply = ""


func _voice(line: String, priority := false) -> void:
	if speech.playing or (voice_wait > 0 and not priority):
		return
	speech.stream = clips[line]
	speech.volume_db = -2.0 if priority else -5.0
	speech.play()
	voice_wait = 4.8


func passenger(kind: String) -> void:
	if not active:
		return
	if kind == "thanks":
		reply = "thanks%d" % random.randi_range(0, 1)
	elif kind == "air":
		_voice("fly")
	elif kind == "slide":
		_voice("slide")
	elif CALLS.has(kind) and (kind == "crash" or random.randf() < 0.42):
		_voice(CALLS[kind] + str(random.randi_range(0, 1)))


func _change_state() -> void:
	idle = 0.0
	var states: Dictionary = game.State
	match game.state:
		states.NAME:
			if last_state != -1:
				_quiet()
				_music("menu")
				cue("back")
		states.SELECT:
			_music("menu")
			cue("confirm")
		states.COUNTDOWN:
			cue("confirm")
			_music("")
			if game.countdown > 2.0:
				_announce(game.stops[0])
		states.PLAY:
			urgent = false
			_music("drive")
		states.RESULTS:
			_quiet()
			_music("menu")
	last_state = game.state


func results() -> void:
	if not active:
		return
	if game.autopilot:
		shutdown()
		return
	var best: bool = game.high_scores.is_empty() or game.rules.score > int(game.high_scores[0].score)
	_hit("record" if best else "result", -5.0, 1.0, "Music")
	mix.accent(2.0)


func _quiet() -> void:
	for entry in loops.values():
		entry.target = 0.0
	for player in [speech, crowd, traffic, flying]:
		player.stop()
	passing = {}
	announced.clear()
	tally_left = 0
	reply = ""
	voice_wait = 0
	gear = 0
	rpm = 0.63
	charge = 0
	in_bank = false
	braking = false
	brake_wait = 0


func tick(dt: float) -> void:
	if not active:
		return
	var states: Dictionary = game.State
	if game.state != last_state:
		_change_state()
	elif game.state == states.SELECT and selected != game.selected_vehicle:
		cue("move")
	elif game.state == states.NAME or game.state == states.RESULTS:
		idle += dt
		# A quieter bed between teams when the cabinet is left unattended.
		loops.menu.target = db_to_linear(-12.0 - clampf((idle - 38.0) * 0.5, 0.0, 8.0))
	selected = game.selected_vehicle
	voice_wait = maxf(0, voice_wait - dt)
	var driving: bool = game.state == states.PLAY or game.state == states.COUNTDOWN
	if driving:
		if game.rules.time_left <= 30.0 and not urgent:
			urgent = true
			_music("hurry")
		_vehicle(dt)
		_world(dt)
		_tally(dt)
	for entry in loops.values():
		if entry.player.bus == &"Music" or not driving:
			_fade(entry, dt * (4.4 if entry.player.bus == &"Music" else 20.0))
	mix.tick(dt, game.tube_camera if driving else 0.0, speech.playing)


func _vehicle(dt: float) -> void:
	var speed := absf(bus.speed)
	var road_speed: float = speed / bus.vehicle.top
	# Hysteresis keeps the engine from hunting between gears near a change point.
	if gear < GEARS.size() and road_speed > GEARS[gear]:
		gear += 1
	elif gear > 0 and road_speed < GEARS[gear - 1] - 3.0:
		gear -= 1
	var load_factor := clampf(bus.throttle + bus.pitch * 2.0, 0.0, 1.0)
	var target := 0.63 + 0.08 * road_speed / (1.0 + 0.77 * gear) + load_factor * 0.14
	rpm = lerpf(rpm, target + (0.19 if bus.airborne else 0.0), minf(1.0, dt * 9.0))
	_layer("motor%d" % selected, -26.5 + 1.8 * load_factor, rpm, dt)
	_layer("load%d" % selected, -42.5 + 17.0 * load_factor, rpm, dt)
	brake_wait -= dt
	if bus.throttle < -0.3 and speed > 4.0 and bus.speed > 0:
		if not braking and brake_wait <= 0.0:
			_foley("brake", -11.0, bus.vehicle.pitch)
			brake_wait = 1.15
		braking = true
	else:
		braking = false
	var pull := minf(1.25, speed / Bus.MAX_SPEED)
	var rolling := speed > 0.8 and not bus.airborne
	var snow := not bus.on_road or bus.slow_factor < 1.0
	if bus.slow_factor < 1.0 and not in_bank:
		_foley("bank", -5.0)
	in_bank = bus.slow_factor < 1.0
	_layer("road", -34.0 + 14.0 * pull if rolling and not snow else -80, 0.68 + pull * 0.6, dt)
	_layer("snow", (-6.0 if bus.drifting else -12.0) if rolling and snow else -80, 0.8 + pull * 0.55, dt)
	_layer("scrape", -12.0 if rolling and bus.get_slide_collision_count() > 0 else -80, 0.8 + pull * 0.48, dt)
	_layer("tyre", -12.0 if bus.drifting and not snow else -80, 0.85 + pull * 0.26, dt)
	var level := Rules.turbo_level(bus.drift_time) if bus.drifting else 0
	if level > charge:
		_hit(CHARGE[level], -4.0)
		mix.accent()
	charge = level
	_layer("charge", -23.0 + charge if bus.drifting else -80, 0.82 + minf(bus.drift_time, 2.0) * 0.32, dt)
	_layer("jet", -12.0 if bus.boost_left > 0 else -80, 0.85 + pull * 0.27, dt)
	_layer("wind", (-9.0 if bus.airborne else -32.0 + pull * 15.0), 0.86 + pull * 0.32, dt, "World")
	_layer("city", -19.0 - game.tube_camera * 15.0, 1.0, dt, "World")


func _announce(stop: Dictionary) -> void:
	if not announced.has(stop.name) and station_names.has(stop.name) and not speech.playing:
		announced[stop.name] = true
		_voice(station_names[stop.name], true)


func _world(dt: float) -> void:
	if flying.playing and is_instance_valid(launched):
		flying.global_position = launched.global_position
	# Select only the closest moving car. The game parks distant traffic nodes off-camera.
	nearby -= dt
	if nearby <= 0:
		nearby = 0.12
		var stop: Dictionary = game._next_stop()
		var distance: float = stop.along - game.offset_now
		if distance > 50 and distance < clampf(absf(bus.speed) * 5.5, 105, 260):
			_announce(stop)
		if distance < 59 and stop.restock <= 0:
			crowd.global_position = stop.pos
			if not crowd.playing:
				crowd.play()
		else:
			crowd.stop()
		var closest := 85.0
		passing = {}
		for car in game.traffic:
			var gap := absf(car.offset - game.offset_now)
			if gap < closest and car.cool <= 0.0:
				closest = gap
				passing = car
		if passing.is_empty():
			traffic.stop()
	if not passing.is_empty() and passing.cool <= 0.0:
		traffic.global_position = passing.node.global_position
		# Project both velocities onto the source-listener axis. Camera shake cannot bend pitch.
		var ray: Vector3 = game.camera.global_position.direction_to(traffic.global_position)
		var velocity: Vector3 = -passing.node.global_basis.z * game.TRAFFIC_SPEED
		traffic.pitch_scale = (343.0 + ray.dot(bus.velocity)) / (343.0 + ray.dot(velocity))
		if not traffic.playing:
			traffic.play()
