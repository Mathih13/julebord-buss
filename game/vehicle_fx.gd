class_name VehicleFx
extends Node3D
## VEHICLES module: everything about a vehicle that only shows. Nothing here changes how the bus drives.
##
## - `tune` gives the materials of a vehicle model their final look. The models come from
##   `tools/build_vehicles.py`, and the material names (`v_paint`, `v_glass`, ...) are the contract.
## - One instance is a child of the player bus. It turns the wheels, works the brake lights, the
##   indicators and the destination display, and owns the real lights of the bus.
## - `traffic_car` and `parked_car` choose the car models for `main.gd`.
##
## The numbers that set the look are the constants below.

const ENABLED := true  # false: plain models and the one old headlight. For measuring the cost of the effects.

# ---- Lamp lenses (emission energy) ----
const HEAD_ENERGY := 6.0
const TAIL_ENERGY := 2.4
const BRAKE_IDLE_ENERGY := 0.5  # The brake lamps glow a little also without the brake, so they read as lamps.
const BRAKE_ENERGY := 10.0
const REVERSE_ENERGY := 5.0
const INDICATOR_ENERGY := 6.0
const BLINKS_PER_SECOND := 1.4

# ---- Real lights of the player bus ----
const HEADLIGHT_ENERGY := 3.6
const HEADLIGHT_RANGE := 75.0
const HEADLIGHT_ANGLE := 41.0
const HEADLIGHT_DIP := 5.0  # Degrees below level.
const HEADLIGHT_COLOUR := Color("fff0d2")
const HEADLIGHT_SHADOWS := true  # Cones, cars and people throw long shadows in the beam. One shadow map.
const TAIL_LIGHT_ENERGY := 0.5  # Red light on the road behind the bus.
const BRAKE_LIGHT_ENERGY := 3.0
const TAIL_LIGHT_RANGE := 9.0
const CABIN_LIGHT_ENERGY := 0.9  # Warm light that spills from the windows onto the road.
const CABIN_LIGHT_RANGE := 7.5
const CABIN_LIGHT_COLOUR := Color("ffd9a0")

# ---- Light you can see in the air: cones in front of the headlamps and halos around lamps ----
const BEAM_STRENGTH := 0.32
const HALO_STRENGTH := 1.0

# ---- Cabin ----
const INTERIOR_GLOW := 0.55  # How much the seats, walls and passengers light themselves.
const INTERIOR_LAMP_GLOW := 4.0  # The ceiling strips.
const INTERIOR_TINT := Color("ffe2b8")
const GLASS_COLOUR := Color(0.035, 0.06, 0.08, 0.36)

# ---- Fairy lights on the roof edge ----
const FAIRY_ENERGY := 4.5
const FAIRY_SPEED := 2.4  # Twinkle speed.

# ---- Paint ----
const PAINT_ROUGHNESS := 0.3
const PAINT_CLEARCOAT := 0.7
const PAINT_CLEARCOAT_ROUGHNESS := 0.12

# ---- Destination display ----
const SIGN_ENERGY := 3.2
const SIGN_COLOUR := Color(1.0, 0.6, 0.08)
const SIGN_FRONT := ["M1|Sørlandssenteret", "God jul!"]  # Text before a `|` is the big line number.
const SIGN_SECONDS := [6.0, 2.5]  # How long each text shows.
const SIGN_SMALL := "M1"  # On the sides and the back.

# ---- Wheels ----
const STEER_ANGLE := 0.42  # Radians of front wheel turn at full lock.

# ---- Cars ----
const TRAFFIC_CARS := ["car_blue", "car_taxi", "car_red", "car_white", "car_green", "car_grey", "car_black", "car_orange"]
const PARKED_CARS := ["car_parked_a", "car_parked_b", "car_parked_c", "car_parked_d", "car_parked_e"]

const GLYPHS := {
	"M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
	"1": [".#.", "##.", ".#.", ".#.", ".#.", ".#.", "###"],
	"S": [".###.", "#...#", "#....", ".###.", "....#", "#...#", ".###."],
	"G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".####"],
	"ø": [".....", "....#", ".###.", "#..##", "#.#.#", "##..#", ".###."],
	"o": [".....", ".....", ".###.", "#...#", "#...#", "#...#", ".###."],
	"r": ["....", "....", "#.##", "##..", "#...", "#...", "#..."],
	"l": ["#.", "#.", "#.", "#.", "#.", "#.", ".#"],
	"a": [".....", ".....", ".###.", "....#", ".####", "#...#", ".####"],
	"n": [".....", ".....", "#.##.", "##..#", "#...#", "#...#", "#...#"],
	"d": ["....#", "....#", ".##.#", "#..##", "#...#", "#...#", ".####"],
	"s": [".....", ".....", ".####", "#....", ".###.", "....#", "####."],
	"e": [".....", ".....", ".###.", "#...#", "#####", "#....", ".###."],
	"t": [".#..", ".#..", "###.", ".#..", ".#..", ".#.#", "..#."],
	"j": ["...#", "....", "..##", "...#", "...#", "#..#", ".##."],
	"u": [".....", ".....", "#...#", "#...#", "#...#", "#..##", ".##.#"],
	"!": ["#", "#", "#", "#", "#", ".", "#"],
	" ": ["...", "...", "...", "...", "...", "...", "..."],
}

static var _shared := {}  # Materials and textures that all vehicles share.
static var _kept := []  # Car scenes stay loaded, so their tuned materials stay.

var bus: Bus
var wheels := []  # {node, radius, steer, angle}
var lamps := {}  # Material name -> materials on the current model.
var tail_light: OmniLight3D
var brake := 0.0
var sign_clock := 0.0
var sign_index := 0


# ---------------------------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------------------------

## Gives every vehicle material under `root` its final look. Returns the materials by name.
static func tune(root: Node) -> Dictionary:
	var found := {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var instance: MeshInstance3D = node
		if String(instance.name).begins_with("glow"):
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh := instance.mesh
		for i in mesh.get_surface_count():
			var material := mesh.surface_get_material(i)
			if material == null:
				continue
			var label := material.resource_name
			if not material.has_meta("fx"):
				var better := _tuned(label, material)
				better.set_meta("fx", true)
				if better != material:
					better.resource_name = label
					mesh.surface_set_material(i, better)
					material = better
			if not found.has(label):
				found[label] = []
			found[label].append(material)
	return found


static func _tuned(label: String, material: Material) -> Material:
	var standard := material as StandardMaterial3D
	if standard == null:
		return material
	match label:
		"v_trim":
			standard.vertex_color_use_as_albedo = true  # The importer sets this on some surfaces only.
		"v_paint":
			standard.vertex_color_use_as_albedo = true
			standard.roughness = PAINT_ROUGHNESS
			standard.clearcoat_enabled = true
			standard.clearcoat = PAINT_CLEARCOAT
			standard.clearcoat_roughness = PAINT_CLEARCOAT_ROUGHNESS
		"v_glass":
			standard.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			standard.albedo_color = GLASS_COLOUR
			standard.roughness = 0.04
			standard.metallic_specular = 0.9
		"v_interior":
			return _shader("interior", "res://shaders/vehicle_interior.gdshader", {
				"glow": INTERIOR_GLOW, "lamp_glow": INTERIOR_LAMP_GLOW, "tint": INTERIOR_TINT})
		"v_lights":
			return _shader("lights", "res://shaders/vehicle_lights.gdshader", {"energy": FAIRY_ENERGY, "speed": FAIRY_SPEED})
		"v_beam":
			return _shader("beam", "res://shaders/vehicle_beam.gdshader", {"strength": BEAM_STRENGTH})
		"v_glow":
			standard.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			standard.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			standard.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			standard.vertex_color_use_as_albedo = true
			standard.cull_mode = BaseMaterial3D.CULL_DISABLED
			standard.disable_fog = true
			standard.disable_receive_shadows = true
			standard.albedo_color = Color(HALO_STRENGTH, HALO_STRENGTH, HALO_STRENGTH, 1.0)
		"v_head":
			standard.emission_energy_multiplier = HEAD_ENERGY
		"v_tail":
			standard.emission_energy_multiplier = TAIL_ENERGY
		"v_brake":
			standard.emission_energy_multiplier = BRAKE_IDLE_ENERGY
		"v_reverse", "v_ind_l", "v_ind_r":
			standard.emission_energy_multiplier = 0.1
		"v_sign_front", "v_sign_side", "v_sign_rear":
			standard.albedo_color = Color.BLACK
			standard.emission_enabled = true
			standard.emission = Color.BLACK  # The texture adds to this colour.
			standard.emission_energy_multiplier = SIGN_ENERGY
			standard.emission_texture = sign_texture(SIGN_FRONT[0] if label == "v_sign_front" else SIGN_SMALL, label == "v_sign_front")
			standard.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material


static func _shader(key: String, path: String, parameters: Dictionary) -> ShaderMaterial:
	if not _shared.has(key):
		var material := ShaderMaterial.new()
		material.shader = load(path)
		for parameter in parameters:
			material.set_shader_parameter(parameter, parameters[parameter])
		_shared[key] = material
	return _shared[key]


# ---------------------------------------------------------------------------------------------
# Destination display
# ---------------------------------------------------------------------------------------------

## A dot-matrix picture of a text, amber on black. A wide display is 120 by 18 dots, a small one 26 by 18.
static func sign_texture(text: String, wide: bool) -> ImageTexture:
	var key := "sign:%s:%s" % [text, wide]
	if _shared.has(key):
		return _shared[key]
	var columns := 120 if wide else 26
	var rows := 18
	var lit := {}
	var parts := text.split("|")
	var runs := []  # [text, scale]
	if parts.size() == 2:
		runs = [[parts[0], 2], [" ", 1], [parts[1], 1]]
	else:
		runs = [[text, 2]]
	var width := -1
	for run in runs:
		width += _run_width(run[0], run[1]) + 1
	var x := maxi((columns - width) / 2, 1)
	for run in runs:
		var scale: int = run[1]
		var top := (rows - 7 * scale) / 2
		for letter in run[0]:
			var glyph: Array = GLYPHS.get(letter, GLYPHS[" "])
			for row in 7:
				for column in glyph[row].length():
					if glyph[row][column] == "#":
						for dy in scale:
							for dx in scale:
								lit[Vector2i(x + column * scale + dx, top + row * scale + dy)] = true
			x += (glyph[0].length() + 1) * scale
		x += 1
	var dot := 6
	var on := Image.create(dot, dot, false, Image.FORMAT_RGB8)
	var off := Image.create(dot, dot, false, Image.FORMAT_RGB8)
	for py in dot:
		for px in dot:
			var reach := Vector2(px - 2.5, py - 2.5).length() / 2.9
			var core := clampf(1.25 - reach * reach, 0.0, 1.0)
			on.set_pixel(px, py, Color(SIGN_COLOUR.r * core, SIGN_COLOUR.g * core, SIGN_COLOUR.b * core))
			off.set_pixel(px, py, Color(SIGN_COLOUR.r * core * 0.05, SIGN_COLOUR.g * core * 0.04, 0.0))
	var image := Image.create(columns * dot, rows * dot, false, Image.FORMAT_RGB8)
	var cell := Rect2i(0, 0, dot, dot)
	for row in rows:
		for column in columns:
			image.blit_rect(on if lit.has(Vector2i(column, row)) else off, cell, Vector2i(column * dot, row * dot))
	image.generate_mipmaps()
	_shared[key] = ImageTexture.create_from_image(image)
	return _shared[key]


static func _run_width(text: String, scale: int) -> int:
	var width := 0
	for letter in text:
		width += (GLYPHS.get(letter, GLYPHS[" "])[0].length() + 1) * scale
	return width


# ---------------------------------------------------------------------------------------------
# Cars
# ---------------------------------------------------------------------------------------------

## Loads every car model once and tunes its materials. The scenes stay loaded, so cars that
## `main.gd` instantiates later share the tuned materials.
static func prepare_cars() -> void:
	if not _kept.is_empty() or not ENABLED:
		return
	var names := {}
	for model in TRAFFIC_CARS + PARKED_CARS:
		names[model] = true
	for model in names:
		var scene: PackedScene = load("res://assets/models/%s.glb" % model)
		_kept.append(scene)
		var sample := scene.instantiate()
		tune(sample)
		sample.free()


## The model of moving car number `index`.
static func traffic_car(index: int) -> Node3D:
	prepare_cars()
	var count := TRAFFIC_CARS.size()
	@warning_ignore("integer_division")
	var model: String = TRAFFIC_CARS[(index + index / count) % count]  # Both directions get all models.
	var car: Node3D = load("res://assets/models/%s.glb" % model).instantiate()
	if ENABLED:
		tune(car)
		var spin := CarWheels.new()
		spin.wheels = car.find_children("wheel_*", "Node3D", true, false)
		car.add_child(spin)
	return car


## The model name of the parked car at a route offset. The same offset always gives the same car.
static func parked_car(offset: float) -> String:
	prepare_cars()
	return PARKED_CARS[int(offset / 3.0) % PARKED_CARS.size()]


## Turns the wheels of a moving car. It reads how far the car moved, so the traffic code stays as it is.
## The traffic code places a car only when the bus is near. Before that, all cars are at the world
## origin, one inside the other. This node hides a car until it has a place.
class CarWheels extends Node:
	var wheels := []
	var last := Vector3.ZERO
	var placed := true

	func _process(_dt: float) -> void:
		var car: Node3D = get_parent()
		var here := car.position
		if (here != Vector3.ZERO) != placed:
			placed = not placed
			for part in car.get_children():
				if part is Node3D:
					part.visible = placed
		var moved := here.distance_to(last)
		last = here
		if moved < 0.0001 or moved > 5.0:  # The car stands still, or it jumped to a new place.
			return
		for wheel: Node3D in wheels:
			wheel.rotate_object_local(Vector3.RIGHT, -moved / wheel.position.y)


# ---------------------------------------------------------------------------------------------
# The player bus
# ---------------------------------------------------------------------------------------------

## Call once, after the bus made its headlight.
func setup(of_bus: Bus) -> void:
	bus = of_bus
	if not ENABLED:
		return
	prepare_cars()
	var beam := bus.headlights
	beam.light_color = HEADLIGHT_COLOUR
	beam.light_energy = HEADLIGHT_ENERGY
	beam.spot_range = HEADLIGHT_RANGE
	beam.spot_angle = HEADLIGHT_ANGLE
	beam.spot_attenuation = 0.52
	beam.light_specular = 0.12
	beam.spot_angle_attenuation = 1.65
	beam.rotation_degrees.x = -HEADLIGHT_DIP
	beam.shadow_enabled = HEADLIGHT_SHADOWS
	beam.position.y = 0.95


## Call after every change of vehicle model.
func dress() -> void:
	wheels.clear()
	lamps.clear()
	tail_light = null
	if not ENABLED:
		return
	lamps = tune(bus.body)
	for node in bus.body.find_children("wheel_*", "Node3D", true, false):
		wheels.append({"node": node, "radius": maxf(node.position.y, 0.1), "steer": String(node.name).begins_with("wheel_0"), "angle": 0.0})
	var length: float = bus.vehicle["length"]
	var rear: Node3D = bus.trailer if bus.trailer else bus.body
	tail_light = OmniLight3D.new()
	tail_light.light_color = Color("ff2a18")
	tail_light.omni_range = TAIL_LIGHT_RANGE
	tail_light.light_energy = TAIL_LIGHT_ENERGY
	tail_light.position = Vector3(0.0, 1.1, (7.6 if bus.trailer else length * 0.5 + 0.7))
	rear.add_child(tail_light)
	for half in ([bus.body, bus.trailer] if bus.trailer else [bus.body]):
		var cabin := OmniLight3D.new()
		cabin.light_color = CABIN_LIGHT_COLOUR
		cabin.light_energy = CABIN_LIGHT_ENERGY
		cabin.omni_range = CABIN_LIGHT_RANGE
		cabin.position = Vector3(0.0, 2.0, (3.5 if half == bus.trailer else (-3.5 if bus.trailer else 0.0)))
		half.add_child(cabin)
	sign_clock = 0.0
	sign_index = 0
	_show_sign()
	brake = 0.0
	_lamp("v_brake", BRAKE_IDLE_ENERGY)


func _lamp(label: String, energy: float) -> void:
	for material in lamps.get(label, []):
		material.emission_energy_multiplier = energy


func _show_sign() -> void:
	for material in lamps.get("v_sign_front", []):
		material.emission_texture = sign_texture(SIGN_FRONT[sign_index], true)


func _process(dt: float) -> void:
	if bus == null or not ENABLED or bus.body == null:
		return
	var steer := -bus.wheel * STEER_ANGLE
	for wheel in wheels:
		wheel["angle"] = fposmod(wheel["angle"] - bus.speed * dt / wheel["radius"], TAU)
		wheel["node"].rotation = Vector3(wheel["angle"], steer if wheel["steer"] else 0.0, 0.0)

	var braking := bus.throttle < -0.05 and bus.speed > 0.5
	brake = move_toward(brake, 1.0 if braking else 0.0, dt * 10.0)
	_lamp("v_brake", lerpf(BRAKE_IDLE_ENERGY, BRAKE_ENERGY, brake))
	_lamp("v_reverse", REVERSE_ENERGY if bus.speed < -0.2 else 0.1)
	if tail_light:
		tail_light.light_energy = lerpf(TAIL_LIGHT_ENERGY, BRAKE_LIGHT_ENERGY, brake)

	# Hazard lights in a drift, the right indicator at a stand, the left one when the bus pulls out.
	var blink := fmod(Time.get_ticks_msec() / 1000.0 * BLINKS_PER_SECOND, 1.0) < 0.5
	var left := bus.drifting or (bus.speed > 0.5 and bus.speed < 12.0 and bus.throttle > 0.0)
	var right := bus.drifting or absf(bus.speed) <= 0.5
	_lamp("v_ind_l", INDICATOR_ENERGY if left and blink else 0.1)
	_lamp("v_ind_r", INDICATOR_ENERGY if right and blink else 0.1)

	sign_clock += dt
	if sign_clock > SIGN_SECONDS[sign_index]:
		sign_clock = 0.0
		sign_index = (sign_index + 1) % SIGN_FRONT.size()
		_show_sign()
