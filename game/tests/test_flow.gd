extends SceneTree
## Plays name entry, a round, results and the next team. Run:
## godot --headless --path game --script res://tests/test_flow.gd

const SAVE := "user://test_highscores.json"


func _initialize() -> void:
	DirAccess.remove_absolute(SAVE)
	var main: Node = load("res://main.tscn").instantiate()
	main.save_path = SAVE
	root.add_child(main)
	await physics_frame
	assert(main.state == main.State.NAME and main.hud["name"].visible, "starts on name entry")

	main._on_name_submitted("   ")
	assert(main.state == main.State.NAME, "a blank name does not start a round")

	main._on_name_submitted("Rød buss")
	assert(main.state == main.State.SELECT and not main.hud["name"].visible and main.hud["select"].visible)
	main._pick_vehicle(1)
	assert(main.bus.vehicle["name"] == "Minibussen" and main.hud["select_bars"][1].value == 5, "picking changes vehicle and stats")
	main._pick_vehicle(2)
	assert(main.bus.trailer != null, "the articulated bus has a rear half")
	main._pick_vehicle(3)
	assert(main.bus.vehicle["name"] == "Bussen" and main.bus.trailer == null, "the list wraps round")
	main._confirm_vehicle()
	assert(main.state == main.State.COUNTDOWN and not main.hud["select"].visible)
	for i in 200:
		await physics_frame
	assert(main.state == main.State.PLAY, "countdown ends in play")
	assert(absf(main.bus.speed) < 0.01, "the bus waits for the driver")

	# Stop at the first stop by hand.
	var open_before: bool = main.stops[0]["restock"] <= 0.0
	for i in 90:
		await physics_frame
	assert(open_before and main.rules.score > 0 and main.stops[0]["restock"] > 0.0, "standing at a stop serves it")
	var scored: int = main.rules.score

	main.bus.global_position += Vector3(40, 0, 25)
	main.bus.speed = 20.0
	main._recover()
	var on_route: Vector3 = main.curve.get_closest_point(main.bus.global_position)
	assert(main.bus.global_position.distance_to(on_route) < 1.0 and main.bus.speed == 0.0, "R returns the bus to the route")
	assert(main.rules.score == scored, "recovering costs no points")

	assert(main.stops[1]["people"].size() == main.stops[1]["count"], "passengers wait at the stops")
	main._serve(1)
	for i in 80:
		await physics_frame
	assert(not main.stops[1]["people"][0]["node"].visible, "served passengers board the bus")
	assert(main.bubbles.size() <= main.MAX_BUBBLES)
	scored = main.rules.score

	_local_lines(main)
	_course(main)
	scored = main.rules.score

	var car: Node3D = main.traffic[0]["node"]
	var crashes: int = main.rules.crashes
	scored = main.rules.score
	for mode in ["boost", "drift", "air", "landing"]:
		main.bus.speed = 30.0
		main.bus.boost_left = 1.0 if mode == "boost" else 0.0
		main.bus.drifting = mode == "drift"
		main.bus.airborne = mode == "air"
		main.bus.since_landing = 0.1 if mode == "landing" else 10.0
		main._hit_car(car, "trafikk")
		assert(main.bus.speed == 30.0 and main.rules.crashes == crashes and main.rules.score == scored, "ramming is free: " + mode)
	main.bus.settle()
	main.bus.boost_left = 0.0
	main.bus.since_landing = 10.0
	main.rules.crash_cooldown = 0.0
	main.bus.speed = 30.0
	main._hit_car(car, "trafikk")
	assert(main.bus.speed < 30.0 and main.rules.crashes == crashes + 1, "a normal car hit still costs")
	scored = main.rules.score

	main.bus.launch()
	assert(main.bus.airborne)
	for i in 240:
		await physics_frame
		if not main.bus.airborne:
			break
	assert(not main.bus.airborne, "the bus lands after a jump")
	assert(main.rules.score >= scored, "a jump never costs points on landing")
	scored = main.rules.score

	main.bus.speed = 0.0
	main.rules.pass_left = 5
	main.rules.express_left = 5
	main.rules.double_left = 5
	main.rules.time_left = 0.05
	for i in 10:
		await physics_frame
	assert(main.state == main.State.RESULTS, "the clock ends the round")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	assert(saved.size() == 1 and saved[0]["team"] == "Rød buss" and int(saved[0]["score"]) == scored, "score is on disk")

	for i in 240:
		await physics_frame
	assert(absf(main.bus.speed) < 0.5, "the bus stops on the results screen")

	main._show_name_entry()
	await physics_frame
	assert(main.state == main.State.NAME, "Enter returns to name entry")
	main._on_name_submitted("Blå buss")
	main._pick_vehicle(2)
	main._confirm_vehicle()
	assert(main.rules.passenger_value == 1.5, "the vehicle sets the passenger value")
	assert(main.rules.score == 0 and main.rules.time_left == Rules.ROUND_SECONDS, "the next team starts clean")
	assert(main.stops[0]["restock"] <= 0.0 and main.bus.speed == 0.0 and main.bus.throttle == 0.0, "the course resets")
	assert(main.stops[1]["people"][0]["node"].visible, "passengers are back for the next team")
	assert(main.rules.pass_left == 0 and main.rules.express_left == 0 and main.rules.double_left == 0)
	assert(main.course.ahead.is_empty() and main.flights.is_empty() and main.said.is_empty())
	assert(main.items.all(func(it): return it.active and it.node.visible and not it.warned))
	assert(main.bus.slow_factor == 1 and not main.bus.rams_cars() and main.report.stops == 0)
	assert(main.bubbles.is_empty(), "bubbles clear between teams")

	var flying := _item(main, "sled")
	main.course.touch(flying)
	assert(main.flights.has(flying.node))
	main._abort_round()
	assert(not main.flights.has(flying.node) and flying.active and flying.node.visible)
	assert(main.state == main.State.NAME and main.hud["name"].visible, "Esc returns to name entry")
	assert(main.high_scores.size() == 1, "an aborted run saves no score")

	var again: Node = load("res://main.tscn").instantiate()
	again.save_path = SAVE
	root.add_child(again)
	await physics_frame
	assert(again.high_scores.size() == 1, "high scores survive a restart")

	# Both scenes still have the menu playing. Let the audio thread release those streams.
	main.audio.shutdown()
	again.audio.shutdown()
	main.queue_free()
	again.queue_free()
	await create_timer(0.3).timeout
	DirAccess.remove_absolute(SAVE)
	print("flow ok")
	quit()


func _item(game: Node, key: String) -> Dictionary:
	return game.items.filter(func(it): return it.kind == key)[0]


func _course(game: Node) -> void:
	var bus: Bus = game.bus
	var rules: Rules = game.rules
	var course: RefCounted = game.course
	var origin := bus.global_transform
	for item in game.items:
		assert(item.lane != 0)
		for stop in game.stops:
			assert(item.pos.distance_to(stop.pos) > 60, "give boarding room")
	var clock := _item(game, "clock")
	assert(game._precise_stop(bus.position))
	assert(not game._precise_stop(bus.position + bus.forward() * 5))
	var before := rules.time_left
	course.touch(clock)
	course.touch(clock)
	assert(rules.time_left == before + Rules.CLOCK_BONUS and not clock.node.visible)
	var fork: Dictionary = game.items.filter(func(it): return it.kind == "clock" and it.lane == -2.5)[0]
	game.offset_now = fork.along - 90
	course.tick()
	assert(course.ahead.size() == 2 and course.ahead[1].kind == "pass")
	var ticket: Dictionary = course.ahead[1]
	course.touch(ticket)
	assert(not fork.active and not fork.node.visible and rules.pass_left == Rules.PASS_SECONDS)
	var streak := rules.streak
	game._on_hit_wall()
	assert(rules.pass_left == 0 and rules.streak == streak and game.report.crash_log.size() == 1)
	rules.crash_cooldown = 0

	var express := _item(game, "express")
	var stop: Dictionary = game.stops[2]
	game.offset_now = stop.along
	bus.position = stop.pos
	bus.speed = 15
	game._check_stops(1.0)
	assert(stop.wait == 0 and stop.restock == 0)
	course.touch(express)
	course.touch(_item(game, "double"))
	var score := rules.score
	game._check_stops(Rules.EXPRESS_HOLD)
	assert(stop.restock > 0 and rules.express_left == 0 and course.boarding())
	var car: Dictionary = game.traffic[0]
	var crashes := rules.crashes
	car.offset = stop.along
	bus.position = game.curve.sample_baked(car.offset) + game._right_of(car.offset) * 3.05 * car.way
	game._move_traffic(0)
	assert(car.cool == 0 and rules.crashes == crashes, "traffic cannot penalise boarding")
	car.offset = car.start
	assert(rules.score == score + 2 * (stop.count * rules.streak * Rules.POINTS_PER_PASSENGER + Rules.PRECISE_STOP))
	rules.double_left = 0

	var jump := _item(game, "air_clock")
	game.offset_now = jump.along
	bus.position = jump.pos + Vector3.UP * 2
	course.tick()
	assert(jump.active, "no aerial bonus on the ground even inside the hitbox")
	bus.airborne = true
	course.tick()
	assert(not jump.active)
	bus.airborne = false
	var sled := _item(game, "sled")
	game.offset_now = sled.along - 100
	course.tick()
	assert(sled.warned and course.ahead[0] == sled)
	var far: Vector3 = sled.node.position
	game.offset_now = sled.along - 8
	course.tick()
	assert(sled.node.position.distance_to(far) > 1 and (sled.node.position - game.curve.sample_baked(sled.along)).dot(sled.side) < 0)
	score = rules.score
	course.touch(sled)
	assert(rules.score == score - Rules.SLED_PENALTY and rules.streak == streak + 1)
	bus.speed = 30
	course.touch(_item(game, "luggage"))
	assert(is_equal_approx(bus.speed, 21.6))
	course.touch(_item(game, "coffee"))
	assert(bus.boost_left == course.BOOST_SECONDS)
	score = rules.score
	for kind in ["sled", "luggage"]:
		course.touch(game.items.filter(func(it): return it.kind == kind and it.active)[0])
	assert(is_equal_approx(bus.speed, 21.6) and score == rules.score)
	course.touch(_item(game, "snow"))
	assert(bus.slow_factor < 1)
	bus.global_transform = origin
	bus.settle()
	bus.boost_left = 0
	game.offset_now = 0
	course.tick()
	assert(bus.slow_factor == 1)


func _local_lines(game: Node) -> void:
	for place in game.STOP_LINES:
		assert(game.stops.any(func(stop): return stop.name == place), place)
		for kind in game.STOP_LINES[place]:
			assert(game.LINES.has(kind), kind)
	var old_offset: float = game.offset_now
	var city_hall: Dictionary = game.stops.filter(func(stop): return stop.name == "Rådhuset")[0]
	game.offset_now = city_hall.along + 25
	assert(game._next_stop().name != city_hall.name)
	game._check_stops(0)
	assert(game.bubbles.back().label.words.text == "Da blir det kommunestyresak!")
	var bridge: Dictionary = game.items.filter(func(it): return it.kind == "ramp" and it.along > 10000)[0]
	game.offset_now = bridge.along
	game._say("air", game.bus)
	assert(game.bubbles.back().label.words.text == "Vi kunne jo brukt Varoddbrua!")
	game.offset_now = old_offset
	game._say("air", game.bus)
	assert(game.bubbles.back().label.words.text == game.LINES.air[0], "local jokes keep the generic lines in order")
	game._clear_bubbles()
