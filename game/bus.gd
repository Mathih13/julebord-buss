class_name Bus
extends CharacterBody3D
## Kart-style handling. The bus always travels where its nose points. A drift is a locked arc,
## and the sideways angle is only the model turning, so a drift cannot spin out.
## Tune the constants by playing.

signal hit_wall
signal landed(seconds: float)
signal drift_ended(seconds: float, cancelled: bool)

## Stats are multipliers on the constants below. `bars` are the 1-5 values shown on the select screen:
## Fart, Akselerasjon, Styring, Passasjerer, Tyngde.
const VEHICLES := [
	{"name": "Bussen", "about": "Gjør alt middels bra.", "model": "bus", "length": 9.0, "hit_length": 9.0, "width": 2.6,
		"top": 1.0, "accel": 1.0, "turn": 1.0, "passengers": 1.0, "keeps_speed": 0.7, "pitch": 1.0, "bars": [3, 3, 3, 3, 3]},
	{"name": "Minibussen", "about": "Rask start og lett å svinge, men få seter.", "model": "minibus", "length": 6.0, "hit_length": 6.0, "width": 2.2,
		"top": 0.96, "accel": 1.35, "turn": 1.25, "passengers": 0.7, "keeps_speed": 0.5, "pitch": 1.35, "bars": [2, 5, 5, 1, 1]},
	{"name": "Leddbussen", "about": "Treg start og vid sving, men full av folk. Knuser biler.", "model": "longbus_front", "rear": "longbus_rear",
		"length": 11.0, "hit_length": 15.0, "width": 2.6,
		"top": 1.06, "accel": 0.72, "turn": 0.8, "passengers": 1.5, "keeps_speed": 0.92, "pitch": 0.75, "bars": [4, 1, 2, 5, 5]},
]
const ACCELERATION := 24.0  # At a standstill. It fades towards top speed, for a punchy start.
const BRAKING := 45.0
const REVERSE_SPEED := 8.0
const COAST_DRAG := 3.0
const MAX_SPEED := 42.0  # 151 km/t. 70 m/s was too fast to drive by hand.
const BOOST_SPEED := 54.0
const TURN_RATE := 1.6  # Radians per second at full lock.
const FULL_TURN_SPEED := 8.0  # Below this speed the bus turns less.
const STEER_RESPONSE := 9.0  # How fast the wheel reaches full lock, per second.
const DRIFT_MIN_SPEED := 12.0
const DRIFT_WIDE := 0.5  # Radians per second when steering out of the drift.
const DRIFT_TIGHT := 1.7  # Radians per second when steering into it.
const DRIFT_ANGLE := 0.5  # Radians the model swings out. Visual only.
const OFFROAD_SPEED := 0.65  # Share of top speed on snow. A boost ignores it.
const HEAD_ON := 0.6  # Wall contact steeper than this counts as a crash. 1 is straight into the wall.
const WALL_ALIGN := 10.0  # How fast a glancing bus turns along the wall.
const CRASH_SPEED := 8.0  # Slower contact is free.
const LANDING_GRACE := 0.3  # Seconds after a landing that still count as landing on something.
const GRAVITY := 24.0
const RAMP_LIFT := 0.32  # Upward speed from a ramp, as a share of road speed.
const RAMP_MIN_LIFT := 7.0
const AIR_TURN := 0.5
const GROUND_LAYER := 2  # Terrain.
const DECK_LAYER := 4  # Bridges and tunnel floors. Shares the road ray at crossings.
const ROAD_LAYER := 8
const STEP_UP := 2.5  # Metres a ray starts above the bus. Must stay below the rock over a tunnel.
const STEP_DOWN := 12.0

var speed := 0.0
var throttle := 0.0  # -1 brake or reverse, 1 accelerate.
var steer := 0.0  # -1 left, 1 right.
var handbrake := false  # The drift button.
var drifting := false
var drift_direction := 0.0
var drift_time := 0.0
var boost_left := 0.0
var slow_factor := 1.0  # Snowbanks set this below 1.
var on_road := true
var body: Node3D
var pitch := 0.0
var wheel := 0.0  # Steering after easing. `steer` is what the driver asks for.
var airborne := false
var vertical := 0.0
var air_time := 0.0
var flight_time := 1.0
var held := false
var vehicle: Dictionary = VEHICLES[0]
var trailer: Node3D  # Rear half of the articulated bus.
var shape: CollisionShape3D
var headlights: SpotLight3D
var fx: VehicleFx  # Wheels, lamps and lights. Visual only.
var since_landing := 10.0


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	shape = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.position.y = 1.7
	add_child(shape)
	headlights = SpotLight3D.new()
	headlights.position.y = 1.2
	headlights.light_color = Color("fff1cf")
	headlights.light_energy = 6.0
	headlights.spot_range = 60.0
	headlights.spot_angle = 38.0
	add_child(headlights)
	fx = VehicleFx.new()
	add_child(fx)
	fx.setup(self)
	apply_vehicle(0)


func apply_vehicle(index: int) -> void:
	vehicle = VEHICLES[index]
	if body:
		remove_child(body)
		body.queue_free()
	body = Node3D.new()
	add_child(body)
	body.add_child(load("res://assets/models/%s.glb" % vehicle["model"]).instantiate())
	trailer = null
	if vehicle.has("rear"):
		trailer = Node3D.new()
		trailer.position.z = 0.4
		body.add_child(trailer)
		trailer.add_child(load("res://assets/models/%s.glb" % vehicle["rear"]).instantiate())
	shape.shape.size = Vector3(vehicle["width"], 3.0, vehicle["length"])
	headlights.position.z = -vehicle["hit_length"] * 0.5 - 0.1
	fx.dress()


## Call after placing the bus by hand.
func settle() -> void:
	speed = 0.0
	throttle = 0.0
	steer = 0.0
	wheel = 0.0
	handbrake = false
	held = false
	drifting = false
	airborne = false
	vertical = 0.0


## True when hitting a car costs nothing: drifting, boosting, or in the air and landing.
func rams_cars() -> bool:
	return drifting or boost_left > 0.0 or airborne or since_landing < LANDING_GRACE


func forward() -> Vector3:
	return -global_transform.basis.z


func launch() -> void:
	if airborne:
		return
	_end_drift(false)
	airborne = true
	vertical = maxf(absf(speed) * RAMP_LIFT, RAMP_MIN_LIFT)
	air_time = 0.0
	flight_time = 2.0 * vertical / GRAVITY


## Cartoon squash and stretch.
func squash(amount := 0.22) -> void:
	var bounce := create_tween()
	bounce.tween_property(body, "scale", Vector3(1.0 + amount, 1.0 - amount, 1.0 + amount * 0.5), 0.07)
	bounce.tween_property(body, "scale", Vector3(1.0 - amount * 0.5, 1.0 + amount, 1.0 - amount * 0.3), 0.1)
	bounce.tween_property(body, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _hop() -> void:
	var jump := create_tween()
	jump.tween_property(body, "position:y", 0.7, 0.09).set_ease(Tween.EASE_OUT)
	jump.tween_property(body, "position:y", 0.0, 0.11).set_ease(Tween.EASE_IN)


func _end_drift(cancelled: bool) -> void:
	if drifting:
		drifting = false
		drift_ended.emit(drift_time, cancelled)


## Height of the drivable surface at a point, or `fallback` if there is none.
func _surface(at: Vector3, near_y: float, fallback: float, centre := false) -> float:
	var space := get_world_3d().direct_space_state
	var from := Vector3(at.x, near_y + STEP_UP, at.z)
	var to := Vector3(at.x, near_y - STEP_DOWN, at.z)
	# One ray through both surfaces selects the upper street when a tunnel
	# lies inside STEP_DOWN. From below, STEP_UP keeps the ray inside the bore.
	for layer in [DECK_LAYER | ROAD_LAYER, GROUND_LAYER]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, layer))
		if hit:
			if centre:
				on_road = layer != GROUND_LAYER
			return hit["position"].y
	return fallback


func _update_drift(dt: float) -> void:
	if handbrake and not held and not airborne:
		_hop()
	held = handbrake
	if drifting:
		drift_time += dt
		if not handbrake or absf(speed) < DRIFT_MIN_SPEED:
			_end_drift(false)
	elif handbrake and not airborne and speed > DRIFT_MIN_SPEED and absf(steer) > 0.3:
		drifting = true
		drift_direction = signf(steer)
		drift_time = 0.0


func _physics_process(dt: float) -> void:
	boost_left = maxf(boost_left - dt, 0.0)
	since_landing += dt
	var boosting := boost_left > 0.0
	var top: float = (BOOST_SPEED if boosting else MAX_SPEED) * vehicle["top"] * slow_factor
	if not on_road and not boosting and not airborne:
		top *= OFFROAD_SPEED

	if throttle > 0.0:
		var push: float = ACCELERATION * vehicle["accel"] * clampf(1.15 - speed / top, 0.15, 1.0)
		speed = move_toward(speed, top, push * throttle * dt)
	elif throttle < 0.0:
		var rate := BRAKING if speed > 0.0 else ACCELERATION
		speed = move_toward(speed, -REVERSE_SPEED, rate * -throttle * dt)
	else:
		speed = move_toward(speed, 0.0, COAST_DRAG * dt)
	if speed > top:  # Boost ended, or the bus left the road.
		speed = move_toward(speed, top, BRAKING * 0.6 * dt)
	if boosting and throttle >= 0.0:
		speed = move_toward(speed, top, ACCELERATION * 2.0 * dt)

	_update_drift(dt)
	wheel = move_toward(wheel, steer, STEER_RESPONSE * dt)
	if drifting:
		# Steering only tightens or widens the arc. It cannot straighten it, so the drift stays predictable.
		var inward := (steer * drift_direction + 1.0) * 0.5
		rotate_y(-drift_direction * lerpf(DRIFT_WIDE, DRIFT_TIGHT, inward) * vehicle["turn"] * dt)
	else:
		var grip := clampf(absf(speed) / FULL_TURN_SPEED, 0.0, 1.0) * signf(speed)
		rotate_y(-wheel * TURN_RATE * vehicle["turn"] * grip * (AIR_TURN if airborne else 1.0) * dt)

	var impact := absf(speed)
	velocity = forward() * speed
	move_and_slide()
	_handle_walls(impact, dt)

	var ahead := forward()
	var here: Vector3 = global_position
	if airborne:
		air_time += dt
		vertical -= GRAVITY * dt
		var next_y := here.y + vertical * dt
		var ground := _surface(here, next_y, -INF, true)
		if next_y <= ground:
			next_y = ground
			airborne = false
			since_landing = 0.0
			landed.emit(air_time)
		global_position.y = next_y
	else:
		var y := _surface(here, here.y, here.y, true)
		global_position.y = y
		var nose := _surface(here + ahead * 4.0, y, y)
		var tail := _surface(here - ahead * 4.0, y, y)
		pitch = lerpf(pitch, atan2(nose - tail, 8.0), minf(dt * 10.0, 1.0))

	# Everything below is visual only.
	var swing := -drift_direction * DRIFT_ANGLE if drifting else 0.0
	var lean := (drift_direction * 0.16 if drifting else wheel * 0.07) * clampf(speed / MAX_SPEED, -1.0, 1.0)
	var dip := 0.02 if throttle < 0.0 and speed > 1.0 else -0.01 * maxf(throttle, 0.0)
	body.rotation.y = lerp_angle(body.rotation.y, swing, minf(dt * 12.0, 1.0))
	if trailer:  # The rear half lags behind and swings out, the wider the faster.
		var fling := (drift_direction * 0.75 if drifting else wheel * 0.5) * clampf(speed / MAX_SPEED, 0.0, 1.0)
		trailer.rotation.y = lerp_angle(trailer.rotation.y, -fling, minf(dt * 4.0, 1.0))
	if airborne:
		body.rotation.z = TAU * clampf(air_time / flight_time, 0.0, 1.0)  # A barrel roll on every jump.
		body.rotation.x = lerpf(body.rotation.x, 0.0, dt * 3.0)
	else:
		body.rotation.z = lerp_angle(body.rotation.z, lean, minf(dt * 6.0, 1.0))
		body.rotation.x = pitch - dip


## Glancing a wall turns the bus along it for free. Only a head-on hit is a crash.
func _handle_walls(impact: float, dt: float) -> void:
	var count := get_slide_collision_count()
	if count == 0:
		return
	var ahead := forward()
	var worst := 0.0
	var wall := Vector3.ZERO
	for i in count:
		var normal := get_slide_collision(i).get_normal()
		normal.y = 0.0
		if normal.length() < 0.1:
			continue
		normal = normal.normalized()
		var steepness := -ahead.dot(normal)
		if steepness > worst:
			worst = steepness
			wall = normal
	if wall == Vector3.ZERO:
		return
	var along := (ahead - wall * ahead.dot(wall)).normalized()
	if along.length() > 0.1:
		rotate_y(ahead.signed_angle_to(along, Vector3.UP) * minf(WALL_ALIGN * dt, 1.0))
	if worst > HEAD_ON:
		speed *= 0.45
		_end_drift(true)
		if impact > CRASH_SPEED:
			hit_wall.emit()
	else:
		speed *= 1.0 - 0.6 * dt
