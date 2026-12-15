extends SceneTree
## Exercise the real bus ray on both levels, then recover from the other deck.
## godot --headless --path game --script ../tools/check_levels.gd

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.save_path = "user://test_levels.json"
	root.add_child(main)
	await physics_frame
	await physics_frame
	main.set_physics_process(false)
	main.bus.set_physics_process(false)
	var csv := FileAccess.open(ProjectSettings.globalize_path("res://../credits/crossings.csv"), FileAccess.READ)
	assert(csv != null)
	csv.get_csv_line()
	var levels := 0
	var failed := 0
	var resets := 0
	while not csv.eof_reached():
		var fields := csv.get_csv_line()
		if fields.size() < 20 or fields[-1] != "separate":
			continue
		for col in [11, 12]:
			var at := Vector3(float(fields[3]), float(fields[col]), -float(fields[4]))
			var y: float = main.bus._surface(at, at.y, -INF)
			levels += 1
			if absf(y - at.y) > 0.25:
				failed += 1
				print("miss ", fields[5], " ", fields[6], " ", at, " actual ", y)
			if float(fields[2]) < 5.0:
				main.bus.position = at
				main._recover()
				var pos: Vector3 = main.bus.position
				var floor_y: float = main.bus._surface(pos, pos.y, -INF)
				assert(absf(pos.y - floor_y) < 0.4, "R landed on the wrong deck at " + str(pos))
				resets += 1
	for stop in main.stops:
		var pos: Vector3 = stop.pos
		assert(absf(main.bus._surface(pos, pos.y, -INF) - pos.y) < 0.4, "stop height " + stop.name)
		main.offset_now = stop.along
		assert(main._next_stop().name == stop.name, "next stop " + stop.name)
	var traffic_samples := 0
	for s in range(5, int(main.curve.get_baked_length()), 5):
		for lane in [-2.8, 2.8]:
			var pos: Vector3 = main.curve.sample_baked(s) + main._right_of(s) * lane
			var dy := absf(main.bus._surface(pos, pos.y, -INF) - pos.y)
			if dy > 0.5:
				failed += 1
				print("traffic height ", s, " ", lane, " ", dy)
			traffic_samples += 1
	for item in main.items:
		var pos: Vector3 = item.pos
		if absf(main.bus._surface(pos, pos.y, -INF) - pos.y) > 0.5:
			failed += 1
			print("item height ", item.along, " ", item.kind)
	print("levels ", levels, " misses ", failed, " resets ", resets, " stops ", main.stops.size(),
		" traffic ", traffic_samples, " items ", main.items.size())
	quit(1 if failed else 0)
