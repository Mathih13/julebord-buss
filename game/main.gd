extends Node3D
## Round flow, course items and HUD. Run with `-- --autopilot` to let the bus drive itself and print a report.

enum State { NAME, SELECT, COUNTDOWN, PLAY, RESULTS }

const STOP_RADIUS := 9.0
const STOP_MAX_SPEED := 9.0  # Rolling stop, about 32 km/t. Full stops cost too much time on a 16.6 km route.
const STOP_HOLD_SECONDS := 0.6
const POWERUP_RESPAWN_SECONDS := 30.0
const BOOST_SECONDS := 5.0
const TRAFFIC_SPEED := 14.0
const POWERUPS := ["coffee", "clock", "double"]
const TRAFFIC_SPACING := 380.0
const TURBO_METER_SECONDS := 2.1
const TURBO_METER_WIDTH := 480.0
const TURBO_COLOURS := [Color("6a7488"), Color("4fb7ff"), Color("ff9a3d"), Color("ff4fd8")]
const TURBO_NAMES := ["", "Mini-turbo", "Super-turbo", "Ultra-turbo"]
const LINED_UP_DEGREES := 20.0
const MAX_BUBBLES := 4
const CAMERA_HEIGHT := 4.6
const CAMERA_BACK := 10.0
const CAMERA_LOOK := 7.0
const CAMERA_AIM := 1.6
const LINES := {
	"waiting": ["Her! HER!", "Endelig!", "Stopp da!", "Du er 40 min forsinket!", "Har du plass til en ski?", "Vi har stått her siden august!"],
	"thanks": ["Takk, sjåfør!", "God jul!", "Var det her jeg skulle?", "Pent kjørt!", "Har du vekslepenger?"],
	"missed": ["Hei! Du kjørte forbi!", "Jeg skulle av der!", "Bussen stopper ikke?!", "Sjåfør! SJÅFØR!"],
	"crash": ["Kaffen min!", "Har du lappen?!", "Mamma!", "Hvor er setebeltet?!", "Jeg vil av!", "Det var vel ikke en kjegle?"],
	"air": ["BUSSEN FLYR!", "Vi letter!", "Står dette i rutetabellen?!", "AAAAAAA!", "Jeg ser huset mitt!"],
	"slide": ["Wiiiii!", "Er dette ekspressbussen?", "Hold dere fast!", "Hvem lærte deg å kjøre?!"],
	"late": ["Nå ble jeg kvalm ...", "For sent, sjåfør!"],
}
const GOLD := Color("ffd23f")
const SOUNDS := ["bell", "crash", "cone", "nisse", "powerup", "beep", "go", "horn"]

var rules := Rules.new()
var state := State.NAME
var team := ""
var high_scores := []
var save_path := "user://highscores.json"  # tests/test_flow.gd points this elsewhere.
var route := {}
var curve := Curve3D.new()
var stops := []  # {name, along, pos, count, wait, restock, beacon}
var items := []  # {kind, pos, node, active, respawn, side}
var traffic := []  # {offset, node}
var last_served := -1
var round_clock := 0.0  # Moving items run on this, so every team meets them at the same time.
var countdown := 3.0
var last_beep := 0
var shake := 0.0
var bubbles := []  # {label, target, height, left}
var said := {}  # Next line per kind. Cycling keeps runs repeatable.
var confetti: GPUParticles3D
var sparks: GPUParticles3D
var bus: Bus
var camera: Camera3D
var hud := {}
var audio := {}
var autopilot := OS.get_cmdline_user_args().has("--autopilot")
var shot_dir := ""
var selected_vehicle := 0
var report := {"stops": 0, "crash_log": [], "finished": false}
var offset_now := 0.0  # Metres along the route, updated each tick.
var tube_camera := 0.0  # 1 while the camera is tucked in for a tunnel.
var camera_heading := Vector3.FORWARD
var camera_y := 0.0
var people_view: People  # game/people.gd
var showcase_fill: OmniLight3D
var sky_fx: Node3D  # game/sky.gd


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shot_dir = arg.trim_prefix("--shots=")
		if arg.begins_with("--vehicle="):
			selected_vehicle = int(arg.trim_prefix("--vehicle="))
	_load_route()
	_load_high_scores()
	_setup_input()
	_build_world()
	_build_course()
	_build_audio()
	_build_hud()
	_show_name_entry()
	if autopilot:
		bus.apply_vehicle(selected_vehicle)
		_start_round("Autopilot")


func _load_route() -> void:
	route = JSON.parse_string(FileAccess.get_file_as_string("res://data/route.json"))
	curve.bake_interval = 2.0
	for i in route["path"].size():
		var p: Array = route["path"][i]
		curve.add_point(Vector3(p[0], route["heights"][i] + 0.1, p[1]))
	for i in route["stops"].size():
		var s: Dictionary = route["stops"][i]
		var at := Vector3(s["x"], s["y"], s["z"])
		stops.append({"name": s["name"], "along": curve.get_closest_offset(at), "pos": at,
			"count": 3 + (i * 5) % 6, "wait": 0.0, "restock": 0.0})  # Fixed, so every team gets the same course.


func _load_high_scores() -> void:
	if FileAccess.file_exists(save_path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if data is Array:
			high_scores = data


func _save_high_scores() -> void:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not save high scores: %s" % FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(high_scores))


func _setup_input() -> void:
	var binds := {
		"gass": [KEY_W, KEY_UP, JOY_AXIS_TRIGGER_RIGHT],
		"brems": [KEY_S, KEY_DOWN, JOY_AXIS_TRIGGER_LEFT],
		"venstre": [KEY_A, KEY_LEFT],
		"hoyre": [KEY_D, KEY_RIGHT],
	}
	if InputMap.has_action("gass"):
		return
	InputMap.add_action("handbrems")
	var space := InputEventKey.new()
	space.physical_keycode = KEY_SPACE
	InputMap.action_add_event("handbrems", space)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	InputMap.action_add_event("handbrems", pad)
	for action in binds:
		InputMap.add_action(action, 0.15)
		for code in binds[action].slice(0, 2):
			var key := InputEventKey.new()
			key.physical_keycode = code
			InputMap.action_add_event(action, key)
		if binds[action].size() > 2:
			var axis := InputEventJoypadMotion.new()
			axis.axis = binds[action][2]
			axis.axis_value = 1.0
			InputMap.action_add_event(action, axis)
	for pair in [["venstre", -1.0], ["hoyre", 1.0]]:
		var stick := InputEventJoypadMotion.new()
		stick.axis = JOY_AXIS_LEFT_X
		stick.axis_value = pair[1]
		InputMap.action_add_event(pair[0], stick)


func _model(model_name: String) -> Node3D:
	return load("res://assets/models/%s.glb" % model_name).instantiate()


func _build_world() -> void:
	var city: Node3D = load("res://assets/city.glb").instantiate()
	add_child(city)
	var ground: Node3D = load("res://ground/ground.gd").new()  # GROUND module: materials of the city mesh.
	add_child(ground)
	ground.dress(city, route)
	# Walls stop the bus. Ground and decks only carry it, so they sit on their own layers.
	for body in city.find_children("*", "StaticBody3D", true, false):
		var label := String(body.get_parent().name) + String(body.name)
		if label.contains("span_deck"):
			body.collision_layer = Bus.DECK_LAYER
		elif label.contains("roads"):
			body.collision_layer = Bus.ROAD_LAYER
		elif label.contains("ground"):
			body.collision_layer = Bus.GROUND_LAYER

	sky_fx = load("res://sky.gd").new()  # SKY module: moon, sky, fog, post effects, lamps, snow.
	sky_fx.setup(self)
	add_child(sky_fx)

	bus = Bus.new()
	add_child(bus)
	bus.hit_wall.connect(_on_hit_wall)
	bus.landed.connect(_on_landed)
	confetti = _particles(140, 1.6, 1.0)
	confetti.one_shot = true
	confetti.emitting = false
	add_child(confetti)
	bus.drift_ended.connect(_on_drift_ended)
	sparks = _particles(90, 0.45, 0.0)
	sparks.position = Vector3(0, 0.4, 3.8)
	sparks.emitting = false
	sparks.process_material.color_initial_ramp = null
	sparks.draw_pass_1.material.vertex_color_use_as_albedo = false
	bus.add_child(sparks)

	camera = Camera3D.new()
	camera.top_level = true
	camera.fov = 70
	camera.far = 1500
	add_child(camera)
	camera.add_child(_snowfall())
	showcase_fill = OmniLight3D.new()
	showcase_fill.light_color = Color("e4eeff")
	showcase_fill.light_energy = 3.1
	showcase_fill.light_specular = 0.45
	showcase_fill.omni_range = 15
	showcase_fill.visible = false
	camera.add_child(showcase_fill)

	_build_route_line()
	_build_garlands()
	_build_trees()


func _snowfall() -> Node3D:
	return sky_fx.snowfall()


## Bright flakes for confetti and slide spray.
func _particles(amount: int, life: float, burst: float) -> GPUParticles3D:
	return sky_fx.particles(amount, life, burst)


func _pop(at: Vector3) -> void:
	confetti.global_position = at
	confetti.restart()


func _glow(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.emission_enabled = true
	material.emission = colour
	return material


## Thin ribbon on the road that shows the line 10 route.
func _build_route_line() -> void:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var length := curve.get_baked_length()
	var offset := 0.0
	while offset <= length:
		var at := curve.sample_baked(offset)
		var side := _right_of(offset) * 0.36
		strip.set_uv(Vector2(0.0, offset))
		strip.add_vertex(at - side + Vector3.UP * 0.1)
		strip.set_uv(Vector2(1.0, offset))
		strip.add_vertex(at + side + Vector3.UP * 0.1)
		offset += 3.0
	var line := MeshInstance3D.new()
	line.mesh = strip.commit()
	var material := ShaderMaterial.new()  # GROUND module: gold with a dark rim and slow arrows. Tune it in the shader.
	material.shader = load("res://ground/ground_route_line.gdshader")
	material.set_shader_parameter("gold", GOLD)
	line.material_override = material
	add_child(line)


## Strings of lights across the street, like Markens gate in December.
func _build_garlands() -> void:
	sky_fx.build_roadside()  # Garlands, street lamps and tunnel light.


## NATURE module: trees and roadside decoration. See game/nature.gd and tools/nature_bake.gd.
func _build_trees() -> void:
	var nature: Script = load("res://nature.gd")
	if nature:
		add_child(nature.new())


func _right_of(offset: float) -> Vector3:
	var ahead := curve.sample_baked(offset + 2.0)
	var behind := curve.sample_baked(offset - 2.0)
	return (ahead - behind).normalized().cross(Vector3.UP)


func _build_course() -> void:
	people_view = People.new()
	add_child(people_view)
	people_view.setup(self)
	for i in stops.size():
		people_view.build_stop(stops[i], i)  # Beacon, label, shelter, passengers and lamp.
		_update_stop(stops[i])

	for entry in route["course"]:
		var offset: float = entry[0] * _route_scale()
		var pos: Vector3 = curve.sample_baked(offset) + _right_of(offset) * entry[1]
		items.append({"kind": entry[2], "pos": pos, "node": _item_node(entry[2], pos, offset),
			"active": true, "respawn": 0.0, "side": _right_of(offset), "along": offset,
			"rotation": items_rotation(entry[2], offset)})

	var start := 600.0
	while start < curve.get_baked_length():
		var car := VehicleFx.traffic_car(traffic.size())
		add_child(car)
		var way := -1.0 if traffic.size() % 2 == 0 else 1.0  # -1 oncoming, 1 same way as the bus.
		traffic.append({"start": start, "offset": start, "node": car, "way": way, "cool": 0.0})
		start += TRAFFIC_SPACING


func items_rotation(kind: String, offset: float) -> Vector3:
	if kind == "car" or kind == "ramp":
		return Vector3(0.0, atan2(-_right_of(offset).z, _right_of(offset).x), 0.0)
	return Vector3.ZERO


func _item_node(kind: String, pos: Vector3, offset: float) -> Node3D:
	var node := _model(VehicleFx.parked_car(offset) if kind == "car" else kind)
	if kind == "car" or kind == "ramp":
		node.rotation.y = atan2(-_right_of(offset).z, _right_of(offset).x)
	node.position = pos
	add_child(node)
	if kind != "car":
		people_view.dress_item(node, kind)
	return node


func _build_audio() -> void:
	for sound in SOUNDS:
		var player := AudioStreamPlayer.new()
		player.stream = load("res://assets/sounds/%s.wav" % sound)
		add_child(player)
		audio[sound] = player
	audio["engine"] = _loop("engine", -9.0)
	audio["music"] = _loop("music", -15.0)
	audio["music"].play()


func _loop(sound: String, volume: float) -> AudioStreamPlayer:
	var stream: AudioStreamWAV = load("res://assets/sounds/%s.wav" % sound).duplicate()
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume
	add_child(player)
	return player


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud["layer"] = layer
	hud["view"] = load("res://hud/hud_view.gd").new()  # HUD module: every display, and the rest of `hud`.
	layer.add_child(hud["view"])
	hud["view"].setup(self)
	hud["name"].text_submitted.connect(_on_name_submitted)
	hud["credits"].text = route["credits"]


func _set_menu(title: String, subtitle: String, body: String) -> void:
	var open := title != ""
	hud["dim"].visible = open
	hud["title"].text = title
	hud["subtitle"].text = subtitle
	hud["center"].text = body
	hud["credits"].visible = open
	hud["map"].visible = not open
	hud["view"].sync()


func _show_name_entry() -> void:
	state = State.NAME
	showcase_fill.visible = false
	_set_menu("SISTE BUSS", "Agder Kaos Trafikk", "")  # The help text and the top three are in hud/hud_menu.gd.
	hud["name"].text = ""
	hud["name"].visible = true
	hud["name"].grab_focus()
	_reset_course()


func _on_name_submitted(text: String) -> void:
	if state == State.NAME and not text.strip_edges().is_empty():
		team = text.strip_edges()
		_show_select()


func _show_select() -> void:
	state = State.SELECT
	showcase_fill.visible = true
	hud["name"].visible = false
	_set_menu("", "", "")
	hud["map"].visible = false
	hud["select"].visible = true
	_pick_vehicle(selected_vehicle)


func _pick_vehicle(index: int) -> void:
	selected_vehicle = posmod(index, Bus.VEHICLES.size())
	bus.apply_vehicle(selected_vehicle)
	var vehicle: Dictionary = bus.vehicle
	hud["select_name"].text = vehicle["name"]  # The arrows are in hud/hud_select.gd.
	hud["select_about"].text = vehicle["about"]
	for i in hud["select_bars"].size():
		hud["select_bars"][i].value = vehicle["bars"][i]


func _confirm_vehicle() -> void:
	hud["select"].visible = false
	_start_round(team)


func _start_round(name_of_team: String) -> void:
	showcase_fill.visible = false
	team = name_of_team
	rules = Rules.new()
	rules.passenger_value = bus.vehicle["passengers"]
	sparks.position.z = bus.vehicle["hit_length"] * 0.5 - 0.6
	_reset_course()
	hud["name"].visible = false
	_set_menu("", "", "")
	state = State.COUNTDOWN
	countdown = 0.0 if autopilot else 3.0
	last_beep = 4
	audio["engine"].play()


func _reset_course() -> void:
	last_served = -1
	round_clock = 0.0
	for car in traffic:
		car["offset"] = car["start"]
		car["cool"] = 0.0
		car["node"].visible = true
		car["node"].scale = Vector3.ONE
	bus.position = stops[0]["pos"]
	var ahead := curve.sample_baked(12.0)
	ahead.y = stops[0]["pos"].y  # The bus body stays level. Only the model tilts.
	bus.look_at_from_position(stops[0]["pos"], ahead, Vector3.UP)
	bus.settle()
	bus.boost_left = 0.0
	camera_heading = bus.forward()
	camera_y = bus.global_position.y + CAMERA_HEIGHT
	for stop in stops:
		stop["wait"] = 0.0
		stop["restock"] = 0.0
		stop["greeted"] = false
		stop["missed"] = false
		for person in stop["people"]:
			person["node"].position = person["spot"]
			person["node"].scale = Vector3.ONE
			person["node"].visible = true
		_update_stop(stop)
	for item in items:
		item["active"] = true
		item["node"].visible = true
		item["node"].position = item["pos"]
		item["node"].rotation = item["rotation"]
	_clear_bubbles()
	_move_camera(1.0)


func _update_stop(stop: Dictionary) -> void:
	var open: bool = stop["restock"] <= 0.0
	stop["beacon"].visible = open


func _unhandled_input(event: InputEvent) -> void:
	if state == State.RESULTS and event.is_action_pressed("ui_accept"):
		_show_name_entry()
	if state == State.SELECT:
		if event.is_action_pressed("ui_left"):
			_pick_vehicle(selected_vehicle - 1)
		elif event.is_action_pressed("ui_right"):
			_pick_vehicle(selected_vehicle + 1)
		elif event.is_action_pressed("ui_accept"):
			_confirm_vehicle()
		elif event.is_action_pressed("ui_cancel"):
			hud["select"].visible = false
			_show_name_entry()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if state == State.PLAY and event.physical_keycode == KEY_H:
		audio["horn"].play()
	if event.physical_keycode == KEY_F11:
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif state == State.PLAY and event.physical_keycode == KEY_R:
		_recover()
	elif (state == State.PLAY or state == State.COUNTDOWN) and event.physical_keycode == KEY_ESCAPE:
		_abort_round()


## Puts the bus back on the route, facing forward. Costs only the time lost.
func _recover() -> void:
	var offset := curve.get_closest_offset(bus.global_position) + 5.0
	var at := curve.sample_baked(offset)
	var ahead := curve.sample_baked(offset + 12.0)
	ahead.y = at.y  # The bus body stays level. Only the model tilts.
	bus.look_at_from_position(at, ahead, Vector3.UP)
	bus.settle()
	_flash("Tilbake på veien")


## Leaves the run without saving a score.
func _abort_round() -> void:
	audio["engine"].stop()
	hud["hint"].text = ""
	hud["hold"].visible = false
	hud["turbo"].visible = false
	sparks.emitting = false
	hud["flash"].text = ""
	_show_name_entry()


func _physics_process(dt: float) -> void:
	match state:
		State.COUNTDOWN:
			countdown -= dt
			var whole := ceili(countdown)
			hud["flash"].text = str(whole) if countdown > 0.0 else ""
			hud["flash"].modulate.a = 1.0
			if whole != last_beep and countdown > 0.0:
				last_beep = whole
				audio["beep"].play()
			if countdown <= 0.0:
				state = State.PLAY
				audio["go"].play()
		State.PLAY:
			_play(dt)
	audio["engine"].pitch_scale = (0.8 + absf(bus.speed) / Bus.BOOST_SPEED * 1.7) * bus.vehicle["pitch"]
	shake = maxf(shake - dt * 3.0, 0.0)
	if state == State.SELECT:
		_showcase_camera()
	elif state == State.NAME or state == State.RESULTS:
		_street_camera()
	else:
		_move_camera(dt * 5.0)
	_update_bubbles(dt)
	_update_hud()


func _play(dt: float) -> void:
	rules.tick(dt)
	round_clock += dt
	offset_now = curve.get_closest_offset(bus.global_position)
	if autopilot:
		_autopilot()
	else:
		bus.throttle = Input.get_action_strength("gass") - Input.get_action_strength("brems")
		bus.steer = Input.get_action_strength("hoyre") - Input.get_action_strength("venstre")
		bus.handbrake = Input.is_action_pressed("handbrems")
	_update_drift_hud()
	_check_stops(dt)
	_check_items(dt)
	_move_traffic(dt)
	var whole := ceili(rules.time_left)
	if whole <= 5 and whole != last_beep and whole > 0:
		last_beep = whole
		audio["beep"].play()
	if shot_dir != "" and Engine.get_physics_frames() % 600 == 0:
		get_viewport().get_texture().get_image().save_png("%s/%d.png" % [shot_dir, Engine.get_physics_frames()])
	if rules.is_over():
		_end_round()


## Sparks and meter while drifting. The sparks change colour at each turbo level.
func _update_drift_hud() -> void:
	sparks.emitting = bus.drifting
	hud["turbo"].visible = bus.drifting
	if bus.drifting:
		var level := Rules.turbo_level(bus.drift_time)
		sparks.draw_pass_1.material.albedo_color = TURBO_COLOURS[level]
		hud["turbo_marker"].position.x = minf(bus.drift_time / TURBO_METER_SECONDS, 1.0) * TURBO_METER_WIDTH - 4.0


func _lined_up() -> bool:
	var road := curve.sample_baked(offset_now + 25.0) - curve.sample_baked(offset_now)
	road.y = 0.0
	return rad_to_deg(bus.forward().angle_to(road)) < LINED_UP_DEGREES


func _on_drift_ended(seconds: float, cancelled: bool) -> void:
	if cancelled or state != State.PLAY:
		return
	var lined_up := _lined_up()
	var result := rules.turbo(seconds, lined_up)
	if result["level"] == 0:
		return
	bus.boost_left = maxf(bus.boost_left, result["boost"])
	audio["powerup"].play()
	var text: String = TURBO_NAMES[result["level"]]
	if result["points"] > 0:
		text += "  +%d" % result["points"]
		if rules.turbo_chain > 1:
			text += "  (x%d)" % rules.turbo_chain
	_flash(("PERFEKT!  " + text) if lined_up else text, TURBO_COLOURS[result["level"]])
	if lined_up:
		_pop(bus.global_position + Vector3.UP * 2.0)
	if result["level"] == 3:
		_say("slide", bus)


## Shows the next line of a kind in a comic bubble over a node.
func _say(kind: String, target: Node3D, seconds := 2.2) -> void:
	var lines: Array = LINES[kind]
	var next: int = said.get(kind, 0)
	said[kind] = next + 1
	for bubble in bubbles.duplicate():  # One speaker, one bubble.
		if bubble["target"] == target:
			bubbles.erase(bubble)
			bubble["label"].queue_free()
	if bubbles.size() >= MAX_BUBBLES:
		bubbles.pop_front()["label"].queue_free()
	var label: Control = hud["view"].say(lines[next % lines.size()])
	bubbles.append({"label": label, "target": target, "left": seconds, "height": 5.5 if target == bus else 3.2})


func _update_bubbles(dt: float) -> void:
	for bubble in bubbles.duplicate():
		bubble["left"] -= dt
		var label: Control = bubble["label"]
		var target: Node3D = bubble["target"]
		if bubble["left"] <= 0.0 or not target.visible:
			bubbles.erase(bubble)
			label.queue_free()
			continue
		var at: Vector3 = target.global_position + Vector3.UP * bubble["height"]
		label.visible = not camera.is_position_behind(at)
		var pin: Control = hud["view"].play.pin
		var avoid := pin.get_global_rect() if pin.visible and pin.modulate.a > 0.25 else Rect2()
		var screen := camera.unproject_position(at)
		if hud["view"].play.banner.visible:
			screen.y = maxf(365, screen.y)
		label.place(screen, avoid)


func _clear_bubbles() -> void:
	for bubble in bubbles:
		bubble["label"].queue_free()
	bubbles.clear()


func _check_stops(dt: float) -> void:
	var hold := 0.0
	var too_fast := false
	for i in stops.size():
		var stop: Dictionary = stops[i]
		if stop["restock"] > 0.0:
			stop["restock"] -= dt
			if stop["restock"] <= 0.0:
				_update_stop(stop)
			continue
		var distance: float = bus.global_position.distance_to(stop["pos"])
		if distance < 75.0 and not stop.get("greeted", false) and not stop["people"].is_empty():
			stop["greeted"] = true
			_say("waiting", stop["people"][0]["node"], 2.6)
		if offset_now > stop["along"] + 20.0 and not stop.get("missed", false):
			stop["missed"] = true
			_say("missed", bus)
		var inside := distance < STOP_RADIUS
		if inside and i == stops.size() - 1:
			_finish()
			return
		if inside and absf(bus.speed) < STOP_MAX_SPEED:
			stop["wait"] += dt
			hold = stop["wait"]
			if stop["wait"] >= STOP_HOLD_SECONDS:
				_serve(i)
				hold = 0.0
		else:
			stop["wait"] = 0.0
			too_fast = too_fast or inside
	hud["hold"].value = hold
	hud["hold"].visible = hold > 0.0
	hud["hint"].text = "BREMS!" if too_fast else ("Slipper på passasjerer ..." if hold > 0.0 else "")


func _serve(index: int) -> void:
	var stop: Dictionary = stops[index]
	var gained := rules.serve_stop(stop["count"])
	_flash("%s  +%d  (x%d)" % [stop["name"], gained, rules.streak], GOLD)
	audio["bell"].play()
	bus.squash()
	_pop(stop["pos"] + Vector3.UP * 3.0)
	hud["action"].burst("board")
	for i in stop["people"].size():
		_board(stop["people"][i]["node"], i)
	if not stop["people"].is_empty():
		_say("thanks", stop["people"][0]["node"], 2.0)
	stop["wait"] = 0.0
	stop["restock"] = 1000000.0  # One-way route: a served stop stays served.
	_update_stop(stop)
	last_served = index
	report["stops"] += 1


## A passenger gets pulled into the bus.
func _board(person: Node3D, order: int) -> void:
	people_view.board(person, order)


func _finish() -> void:
	report["finished"] = true
	report["seconds"] = Rules.ROUND_SECONDS - rules.time_left
	_flash("Endestasjon!  +%d" % rules.finish(), GOLD)
	audio["bell"].play()


func _check_items(dt: float) -> void:
	bus.slow_factor = 1.0
	for item in items:
		if not item["active"]:
			if item["respawn"] > 0.0:
				item["respawn"] -= dt
				if item["respawn"] <= 0.0:
					item["active"] = true
					item["node"].visible = true
			continue
		var node: Node3D = item["node"]
		if absf(item["along"] - offset_now) > 120.0:
			continue
		if item["kind"] == "nisse":
			var phase := round_clock / 0.9
			node.position = item["pos"] + item["side"] * sin(phase) * 5.0
			node.position.y = item["pos"].y + absf(sin(phase * 5.0)) * 0.12
			var heading: Vector3 = item["side"] * signf(cos(phase))
			node.rotation.y = atan2(heading.x, heading.z)
		elif item["kind"] in POWERUPS:
			node.rotate_y(dt * 2.0)
			node.position.y = item["pos"].y + 1.6 + sin(round_clock * 2.5) * 0.2
		if _touches_bus(node.position, 3.5 if item["kind"] == "snow" else 0.4):
			_touch(item)


## True when a point is within `pad` metres of the bus body. Matches the box, so a near miss stays a miss.
func _touches_bus(point: Vector3, pad: float) -> bool:
	var local := bus.to_local(point)
	return absf(local.x) < bus.vehicle["width"] * 0.5 + pad and absf(local.z) < bus.vehicle["hit_length"] * 0.5 + pad and absf(local.y) < 4.0


func _touch(item: Dictionary) -> void:
	match item["kind"]:
		"ramp":
			if not bus.airborne and bus.speed > 6.0:
				bus.launch()
				audio["powerup"].play()
				_say("air", bus)
		"car":
			item["active"] = false
			item["respawn"] = 0.0
			_hit_car(item["node"], "parkert bil")
		"snow":
			bus.slow_factor = 0.5
		"cone":
			var cost := rules.cone()
			_flash("Kjegle!  -%d" % cost if cost > 0 else "Kjegle!", Color("ff9a3d"))
			audio["cone"].play()
			bus.speed *= 0.8
			item["active"] = false
			item["respawn"] = 0.0
			_knock(item["node"])
		"nisse":
			var lost := rules.crash(Rules.NISSE_PENALTY)
			if rules.crash_cooldown == Rules.CRASH_COOLDOWN:
				_flash("HO HO HO!  -%d" % lost if lost > 0 else "HO HO HO!", Color("ff5a5a"))
				audio["nisse"].play()
				bus.speed *= 0.7
				shake = 0.6
				_say("crash", bus)
			item["active"] = false
			item["respawn"] = POWERUP_RESPAWN_SECONDS
			_launch(item["node"])
		"coffee":
			bus.boost_left = BOOST_SECONDS
			_flash("Kaffe! Turbo", Color("ffc27a"))
			audio["powerup"].play()
			_take(item, POWERUP_RESPAWN_SECONDS)
		"clock":
			rules.time_left += Rules.CLOCK_BONUS
			_flash("+%d sekunder" % Rules.CLOCK_BONUS, Color("6fe39b"))
			audio["powerup"].play()
			_take(item, POWERUP_RESPAWN_SECONDS)
		"double":
			rules.double_left = Rules.DOUBLE_SECONDS
			_flash("Dobbel poeng!", GOLD)
			audio["powerup"].play()
			_take(item, POWERUP_RESPAWN_SECONDS)


func _take(item: Dictionary, respawn: float) -> void:
	item["active"] = false
	item["respawn"] = respawn
	item["node"].visible = false
	people_view.taken(item)


## A car always flies. It only costs the driver when the bus is not ramming.
func _hit_car(node: Node3D, what: String) -> void:
	_launch(node)
	if bus.rams_cars():
		hud["action"].burst("ram")
		audio["cone"].play()
		_pop(node.position + Vector3.UP * 2.0)
		return
	_on_hit_wall(what)
	bus.speed *= bus.vehicle["keeps_speed"]


## Throws something high into the air, spinning, the way the bus was heading.
func _launch(node: Node3D) -> void:
	var away := bus.forward() * (20.0 + absf(bus.speed)) + Vector3.UP * 26.0
	var flight := create_tween().set_parallel()
	flight.tween_property(node, "position", node.position + away, 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	flight.tween_property(node, "rotation", node.rotation + Vector3(11.0, 7.0, 5.0), 1.3)
	flight.chain().tween_callback(func(): node.visible = false)
	people_view.launched(node)


func _on_landed(seconds: float) -> void:
	if state != State.PLAY:
		return
	_flash("Luftbuss!  +%d" % rules.air(seconds), Color("7fd7ff"))
	bus.squash(0.32)
	hud["action"].burst("land")
	shake = 0.4
	_pop(bus.global_position + Vector3.UP)
	audio["cone"].play()


## Sends a cone flying from the front of the bus.
func _knock(node: Node3D) -> void:
	var away := -bus.global_transform.basis.z * 8.0 + Vector3.UP * 3.0
	var flight := create_tween().set_parallel()
	flight.tween_property(node, "position", node.position + away, 0.5)
	flight.tween_property(node, "rotation", Vector3(6.0, 2.0, 4.0), 0.5)
	flight.chain().tween_callback(func(): node.visible = false)
	people_view.knocked(node)


func _move_traffic(dt: float) -> void:
	var length := curve.get_baked_length()
	for car in traffic:
		if car["cool"] > 0.0:  # Launched. It returns to the road later.
			car["cool"] -= dt
			if car["cool"] <= 0.0:
				car["node"].visible = true
			continue
		car["offset"] = fposmod(car["offset"] + car["way"] * TRAFFIC_SPEED * dt, length)
		if absf(car["offset"] - offset_now) > 500.0:
			continue
		var offset: float = car["offset"]
		var side := _right_of(offset)
		var pos: Vector3 = curve.sample_baked(offset) + side * 2.8 * car["way"]
		car["node"].position = pos
		# Pitch only the visual node. Position and the hit test use the same route sample.
		var rise := curve.sample_baked(offset + 2.0) - curve.sample_baked(offset - 2.0)
		var pitch := atan2(rise.y, Vector2(rise.x, rise.z).length()) * float(car["way"])
		car["node"].rotation = Vector3(pitch, atan2(-side.z, side.x) + (PI if car["way"] < 0.0 else 0.0), 0.0)
		if _touches_bus(pos, 0.6):
			car["cool"] = 12.0
			_hit_car(car["node"], "trafikk")


func _on_hit_wall(what := "vegg") -> void:
	if state != State.PLAY:
		return
	var lost := rules.crash()
	if rules.crash_cooldown == Rules.CRASH_COOLDOWN:
		_flash("Krasj!  -%d" % lost if lost > 0 else "Krasj!", Color("ff5a5a"))
		audio["crash"].play()
		shake = 0.8
		bus.squash(0.3)
		hud["action"].burst("crash")
		_pop(bus.global_position + Vector3.UP * 2.0)
		_say("crash", bus)
		report["crash_log"].append("%s@%dm t=%d" % [what, curve.get_closest_offset(bus.global_position), Rules.ROUND_SECONDS - rules.time_left])


func _end_round() -> void:
	state = State.RESULTS
	bus.throttle = 0.0
	bus.steer = 0.0
	audio["engine"].stop()
	audio["horn"].play()
	hud["hint"].text = ""
	hud["hold"].visible = false
	hud["turbo"].visible = false
	sparks.emitting = false
	_clear_bubbles()
	if autopilot:
		print("REPORT ", JSON.stringify({"score": rules.score, "passengers": rules.passengers,
			"crashes": rules.crashes, "stops": report["stops"], "crash_log": report["crash_log"],
			"finished": report["finished"], "seconds": snappedf(report.get("seconds", Rules.ROUND_SECONDS), 0.1),
			"reached_m": int(offset_now), "route_m": int(curve.get_baked_length())}))
		get_tree().quit()
		return
	high_scores = Rules.add_high_score(high_scores, team, rules.score, bus.vehicle["name"])
	_save_high_scores()
	_set_menu(team, "%d poeng" % rules.score, "")  # The rest of the results screen is in hud/hud_results.gd.


func _flash(text: String, colour := Color.WHITE) -> void:
	hud["flash"].text = text
	hud["view"].flash(text, colour)


## First open stop still ahead of the bus.
func _next_stop() -> Dictionary:
	for stop in stops:
		if stop["restock"] <= 0.0 and stop["along"] > offset_now - STOP_RADIUS:
			return stop
	return stops[-1]


## The distance to the bus stays fixed. Only the heading and height are smoothed: smoothing the position
## would leave the camera further behind the faster the bus goes.
func _move_camera(weight: float) -> void:
	var pull := clampf(absf(bus.speed) / Bus.MAX_SPEED, 0.0, 1.3)
	tube_camera = move_toward(tube_camera, 1.0 if _in_tunnel() else 0.0, 0.08)
	camera_heading = camera_heading.slerp(bus.forward(), clampf(weight * 1.3, 0.0, 1.0)).normalized()
	var height := lerpf(CAMERA_HEIGHT + pull * 0.6, 3.6, tube_camera)  # The tunnel roof is 7 m up.
	var back := lerpf(CAMERA_BACK + pull * 2.0, 9.0, tube_camera)
	var at := bus.global_position
	camera_y = lerpf(camera_y, at.y + height, clampf(weight * 2.0, 0.0, 1.0))
	camera.position = Vector3(at.x, camera_y, at.z) - camera_heading * back
	var jolt := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * shake
	var ahead := CAMERA_LOOK + pull * 8.0
	camera.look_at(at + camera_heading * ahead + Vector3.UP * CAMERA_AIM + jolt, Vector3.UP)
	camera.fov = lerpf(camera.fov, 66.0 + pull * 14.0, clampf(weight, 0.0, 1.0))


## The curve is a little shorter than the mapped route, because sampling trims corners.
func _route_scale() -> float:
	return curve.get_baked_length() / route["length_m"]


func _in_tunnel() -> bool:
	for tunnel in route["tunnels"]:
		if offset_now > tunnel[0] * _route_scale() - 40.0 and offset_now < tunnel[1] * _route_scale() + 10.0:
			return true
	return false


## Gentle sweep on the road side of the vehicle. The shelter stands on the other side and would block the view.
func _showcase_camera() -> void:
	var sweep := 0.70 + sin(Time.get_ticks_msec() / 2400.0) * 0.29
	var side := -bus.global_transform.basis.x  # Left of the bus, away from the shelter.
	var at := bus.global_position
	var reach: float = 6.3 + bus.vehicle["hit_length"] * 0.74
	camera.position = at + (side * cos(sweep) + bus.forward() * sin(sweep)) * reach + Vector3.UP * 3.2
	camera.look_at(at + Vector3.UP * 1.6, Vector3.UP)
	# Aim right of the vehicle, so it stands clear of the stats panel.
	camera.look_at(at + Vector3.UP * 1.6 + camera.global_transform.basis.x * reach * 0.25, Vector3.UP)
	camera.fov = 48.0
	showcase_fill.position = Vector3(-2.5, 2.1, -reach * 0.58)


## A slow dolly down the M1 through the shopping streets. Stay below
## the garlands and follow the route centre so the camera clears the facades.
func _street_camera() -> void:
	var phase := Time.get_ticks_msec() / 11500.0
	var offset := lerpf(stops[5].along, stops[6].along, 0.24 + 0.105 * sin(phase))
	camera.position = curve.sample_baked(offset) + Vector3.UP * (3.7 + 0.28 * sin(phase * 1.7))
	camera.look_at(curve.sample_baked(offset + 19.0) + Vector3.UP * 3.1, Vector3.UP)
	camera.fov = 69.0


func _update_hud() -> void:
	var playing := state == State.PLAY or state == State.COUNTDOWN
	hud["score"].text = "%d poeng" % rules.score if playing else ""
	hud["clock"].text = "%d" % ceili(rules.time_left) if playing else ""
	hud["clock"].modulate = Color("ff5a5a") if rules.time_left <= 10.0 else Color.WHITE
	hud["speed"].text = "%d km/t" % absf(bus.speed * 3.6) if playing else ""
	# The HUD projects a pin over the next open stop.
	var next := _next_stop()
	for stop in stops:
		var is_next := is_same(stop, next)
		var close: bool = bus.global_position.distance_to(stop["pos"]) < 200.0
		people_view.show_stop(stop, is_next, close, playing)  # Beacon strength and the mood of the crowd.
	var status := ""
	if playing:
		status = "Rekke x%d" % maxi(rules.streak, 1)
		if rules.double_left > 0.0:
			status += "   DOBBEL POENG"
		if bus.boost_left > 0.0:
			status += "   TURBO"
		status += "\nNeste: %s" % _next_stop()["name"]
		status += "\n%.1f km til Sørlandssenteret" % maxf((curve.get_baked_length() - offset_now) / 1000.0, 0.0)
	hud["status"].text = status


## Angle to the route ahead, as a steering value. The look-ahead grows with speed.
func _steer_to_route() -> float:
	var target := curve.sample_baked(offset_now + maxf(14.0, bus.speed * 0.35))
	var local := bus.to_local(target)
	return clampf(atan2(local.x, -local.z) * 2.0, -1.0, 1.0)


## Sharpest turn in the road ahead, in degrees over 20 m.
func _bend_ahead() -> float:
	var sharpest := 0.0
	var reach := maxf(bus.speed * 1.0, 30.0)
	var step := 10.0
	var at := 0.0
	while at < reach:
		var a := curve.sample_baked(offset_now + at)
		var b := curve.sample_baked(offset_now + at + step)
		var c := curve.sample_baked(offset_now + at + step * 2.0)
		sharpest = maxf(sharpest, rad_to_deg((b - a).angle_to(c - b)))
		at += step
	return sharpest


## Follows the route and brakes for every stop. Used for run time and collision checks.
func _autopilot() -> void:
	bus.steer = _steer_to_route()
	var to_stop: float = maxf(_next_stop()["along"] - offset_now - 3.0, 0.0)
	var for_stop := sqrt(2.0 * Bus.BRAKING * 0.7 * to_stop) + STOP_MAX_SPEED * 0.6
	if OS.get_cmdline_user_args().has("--nonstop"):
		for_stop = Bus.BOOST_SPEED
	var for_bend := Bus.MAX_SPEED * clampf(1.2 - _bend_ahead() / 90.0, 0.4, 1.0)
	var wanted := minf(for_stop, for_bend)
	bus.throttle = 1.0 if bus.speed < wanted else -1.0
