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
	assert(main.bubbles.is_empty(), "bubbles clear between teams")

	main._abort_round()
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
	await create_timer(0.08).timeout
	DirAccess.remove_absolute(SAVE)
	print("flow ok")
	quit()
