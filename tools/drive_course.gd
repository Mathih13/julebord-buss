extends SceneTree
## Replay fallible drivers with the actual bus, street collision, stops, items and traffic.
## godot --headless --audio-driver Dummy --fixed-fps 8 --path game --script ../tools/drive_course.gd -- --sound-off 0 0 8
## Last three arguments are vehicle, skill (0..2), number of seeds.

const DT := 1.0 / 60
var game: Node
var bus: Bus
var rng := RandomNumberGenerator.new()
var skill: int
var plans := {}
var taking := {}
var stats := {}
var previous_score := 0
var last_progress := 0.0
var stalled := 0
var drift_wait := 0
var sway := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var vehicle := int(args[-3])
	skill = int(args[-2])
	game = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("driver_%d.json" % OS.get_process_id())
	root.add_child(game)
	await physics_frame
	game.set_physics_process(false)
	bus = game.bus
	game._pick_vehicle(vehicle)
	bus.drift_ended.connect(func(_seconds, _cancelled): record("drift"))
	bus.landed.connect(func(_seconds): record("air"))
	bus.hit_wall.connect(func(): record("loss"))
	await physics_frame
	for trial in int(args[-1]):
		rng.seed = 909 + trial
		game.report.finished = false
		sway = 0.0
		game._start_round("Prøvetur")
		game.state = game.State.PLAY
		stats = {"vehicle": vehicle, "skill": skill, "trial": trial, "boarding": 0,
			"precise": 0, "drift": 0, "air": 0, "loss": 0, "finish": 0, "seconds": 0, "resets": 0}
		previous_score = 0
		stalled = 0
		last_progress = 0
		drift_wait = 0
		plans.clear()
		taking.clear()
		for stop in game.stops:
			# A late brake often overshoots the circle. Some drivers skip a stop altogether.
			var attempt: bool = rng.randf() < [0.84, 0.94, 1.0][skill]
			plans[stop.along] = rng.randf_range(0.46, [1.27, 0.98, 0.77][skill]) if attempt else 0.0
		for item in game.items:
			taking[item.along] = rng.randf() < [0.33, 0.65, 0.94][skill]
		rng.seed = 291 + trial
		while not game.rules.is_over():
			step()
			await physics_frame
		stats.score = game.rules.score
		stats.crashes = game.rules.crashes
		stats.stops = game.stops.filter(func(s): return s.restock > 0).size()
		stats.metres = int(game.offset_now)
		print("RUN ", JSON.stringify(stats))
	quit()


func record(key: String) -> void:
	stats[key] += game.rules.score - previous_score
	previous_score = game.rules.score


func step() -> void:
	game.rules.tick(DT)
	game.round_clock += DT
	game.offset_now = game.curve.get_closest_offset(bus.position)
	if game.offset_now > last_progress + 1:
		last_progress = game.offset_now
		stalled = 0
	stalled += 1
	if stalled > 180:
		game._recover()
		stats.resets += 1
		stalled = 0
	drive()
	var time: float = game.rules.time_left
	var old_stop: int = game.last_served
	game._check_stops(DT)
	if game.last_served != old_stop and game._precise_stop(game.stops[game.last_served].pos):
		stats.precise += 1
	record("finish" if game.report.finished else "boarding")
	game._check_items(DT)
	game._move_traffic(DT)
	stats.seconds += roundi(maxf(0, game.rules.time_left - time))
	record("loss")


func drive() -> void:
	var at: float = game.offset_now
	var target: Dictionary = game._next_stop()
	var gap: float = target.along - at
	var brake: float = plans[target.along]
	var look := maxf(14, bus.speed * 0.4)
	var lane := 0.0
	if roundi(game.round_clock * 60) % 42 == 0:
		sway = rng.randf_range(-1, 1) * [1.85, 1.1, 0.45][skill]
	if gap > 40:
		for item in game.items:
			var d: float = item.along - at
			if d < -3 or d > 85 or not item.active or not taking[item.along]:
				continue
			var side: float = (item.pos - game.curve.sample_baked(item.along)).dot(item.side)
			if item.kind in ["car", "cone", "snow", "nisse", "sled", "luggage"]:
				lane = -2.2 if side > 0 else 2.2
			else:
				lane = side
			lane *= 1.0 - smoothstep(33, 85, d)
			break
		for car in game.traffic:
			if car.cool <= 0 and car.offset > at and car.offset < at + 48 and not bus.rams_cars() and skill > 0:
				if lane * car.way > 0:
					lane *= 0.42 if skill == 1 else 0.22
	var aim: Vector3 = game.curve.sample_baked(at + look) + game._right_of(at + look) * (lane + sway)
	var local := bus.to_local(aim)
	bus.steer = clampf(atan2(local.x, -local.z) * 2.0, -1, 1)
	var bend: float = game._bend_ahead()
	var wanted := (Bus.BOOST_SPEED if bus.boost_left > 0 else Bus.MAX_SPEED) * float(bus.vehicle.top)
	wanted *= minf([0.85, 0.97, 1.0][skill], clampf(1.13 - bend / 80, 0.37, 1))
	if brake > 0 and gap > -6:
		var roll := 4.8
		if skill > 0 and game.rules.express_left > 1:
			roll = 12
		wanted = minf(wanted, sqrt(2 * Bus.BRAKING * brake * maxf(gap - 4, 0)) + roll)
	bus.throttle = 1 if bus.speed < wanted else -1
	drift_wait -= 1
	if bus.drifting:
		bus.handbrake = bus.drift_time < 1.65 and bus.steer * bus.drift_direction > -0.23 and gap > 30
		drift_wait = 100
	elif drift_wait < 0 and bend > 8 and absf(bus.steer) > 0.3 and bus.speed > 16 and gap > 60:
		bus.handbrake = rng.randf() < [0.12, 0.58, 0.96][skill]
		drift_wait = 55
	else:
		bus.handbrake = false
