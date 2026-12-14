extends SceneTree
## Run: godot --headless --path game --script res://tests/test_rules.gd


func _init() -> void:
	var r := Rules.new()
	assert(r.serve_stop(4) == 40, "first stop is x1")
	assert(r.serve_stop(3) == 60, "streak of 2 doubles the stop")
	assert(r.score == 100 and r.passengers == 7)

	r.double_left = 5.0
	assert(r.serve_stop(1) == 60, "streak 3 and double points")
	r.double_left = 0.0

	assert(r.crash() == 50 and r.streak == 0 and r.crashes == 1, "crash costs points and the streak")
	assert(r.crash() == 0 and r.crashes == 1, "cooldown makes one scrape one crash")
	r.tick(Rules.CRASH_COOLDOWN)
	assert(r.crash(100000) == 110 and r.score == 0, "score never goes below zero")
	assert(r.cone() == 0)

	for i in Rules.MAX_STREAK + 3:
		r.serve_stop(1)
	assert(r.streak == Rules.MAX_STREAK, "streak has a ceiling")

	r.tick(Rules.ROUND_SECONDS - Rules.CRASH_COOLDOWN - 1.0)
	assert(not r.is_over())
	r.tick(10.0)
	assert(r.is_over() and r.time_left == 0.0, "clock stops at zero")

	var seats := Rules.new()
	seats.passenger_value = 1.5
	assert(seats.serve_stop(4) == 60, "more seats pay more per passenger")

	var f := Rules.new()
	f.time_left = 12.5
	assert(f.finish() == 13 * Rules.FINISH_POINTS_PER_SECOND and f.score == 260 and f.is_over(), "finish pays for time left")

	var s := Rules.new()
	assert(s.turbo(0.3, true) == {"level": 0, "points": 0, "boost": 0.0} and s.turbo_chain == 0, "a short drift pays nothing")
	assert(s.turbo(0.7, false) == {"level": 1, "points": 5, "boost": 0.7}, "blue turbo")
	assert(s.turbo(5.0, true) == {"level": 3, "points": 0, "boost": 1.8} and s.turbo_chain == 1, "a quick repeat keeps the boost but pays nothing")
	s.tick(Rules.TURBO_POINT_GAP)
	assert(s.turbo(1.5, false)["points"] == 20 and s.turbo_chain == 2, "turbos chain")
	s.tick(Rules.TURBO_POINT_GAP)
	assert(s.turbo(5.0, false)["points"] == 60, "holding longer never loses the turbo")
	s.tick(Rules.TURBO_POINT_GAP)
	assert(s.turbo(5.0, true)["points"] == 120 and s.turbo_chain == Rules.MAX_TURBO_CHAIN, "lined up doubles it, and this is the ceiling")
	var stop := Rules.new()
	stop.streak = 2
	assert(stop.serve_stop(5) > 120, "the best drift pays less than one good stop")
	s.crash()
	assert(s.turbo_chain == 0, "a crash breaks the chain")
	var air_before := s.score
	assert(s.air(1.5) == 180 and s.score == air_before + 180, "air time pays")

	var list := Rules.add_high_score([], "Rød", 100)
	list = Rules.add_high_score(list, "Blå", 300)
	list = Rules.add_high_score(list, "Rød", 50)
	assert(list.size() == 2 and list[0]["team"] == "Blå", "highest first")
	assert(list[1]["score"] == 100, "a worse retry keeps the best score")
	list = Rules.add_high_score(list, "Rød", 500, "Minibussen")
	assert(list[0]["vehicle"] == "Minibussen", "the list remembers the vehicle of the best run")
	list = Rules.add_high_score(list, "Rød", 400, "Leddbussen")
	assert(list[0]["vehicle"] == "Minibussen", "a worse run keeps the old vehicle")
	assert(list[0]["team"] == "Rød" and list[0]["score"] == 500, "a better retry moves up")
	for i in 20:
		list = Rules.add_high_score(list, "Lag %d" % i, i)
	assert(list.size() == Rules.MAX_HIGH_SCORES and list[0]["score"] == 500, "list keeps the top ten")

	print("rules ok")
	quit()
