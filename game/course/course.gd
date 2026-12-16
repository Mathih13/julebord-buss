extends RefCounted
## One-way encounters. Gameplay motion is a function of round time or the
## driver's approach. Never use render time, tween state or a random roll.
const BOOST_SECONDS := 5.0
const WARN_AT := 125.0
const PICKUPS := ["pass", "express", "coffee", "clock", "air_clock", "double"]
const PAD := {"car": 0.6, "snow": 2.85, "luggage": 0.8, "sled": 1.05, "ramp": 0.8}
var game: Node
var bus: Bus
var ahead := []  # One encounter, possibly a fork, for the HUD.


func build(main: Node) -> void:
	game = main
	bus = game.bus
	for entry in JSON.parse_string(FileAccess.get_file_as_string("res://data/course.json")):
		var offset: float = entry[0]
		var lane: float = entry[1]
		var kind: String = entry[2]
		var side: Vector3 = game._right_of(offset)
		var pos: Vector3 = game.curve.sample_baked(offset) + side * lane
		var model := "clock" if kind == "air_clock" else kind
		var node: Node3D = game._model(VehicleFx.parked_car(offset) if kind == "car" else model)
		var yaw := atan2(-side.z, side.x)
		var rise: Vector3 = game.curve.sample_baked(offset + 4) - game.curve.sample_baked(offset - 4)
		var pitch := atan2(rise.y, Vector2(rise.x, rise.z).length()) if kind in ["ramp", "car"] else 0.0
		if kind == "ramp":
			node.scale.x = 0.52
		node.position = pos
		game.add_child(node)
		if kind != "car":
			game.people_view.dress_item(node, kind)
		game.items.append({"kind": kind, "node": node, "along": offset, "lane": lane,
			"pos": pos, "side": side, "yaw": yaw, "pitch": pitch, "active": true, "warned": false})


func reset() -> void:
	ahead.clear()
	bus.slow_factor = 1
	bus.since_landing = 10
	for item in game.items:
		item.active = true
		item.warned = false
		item.node.visible = true
		_pose(item, INF)


func boarding() -> bool:
	if absf(bus.speed) >= Rules.EXPRESS_SPEED:
		return false
	for stop in game.stops:
		if bus.position.distance_to(stop.pos) < game.STOP_RADIUS:
			return true
	return false


func _pose(item: Dictionary, gap: float) -> void:
	var node: Node3D = item.node
	var t: float = game.round_clock
	node.position = item.pos
	node.rotation = Vector3(item.pitch, item.yaw, 0)
	match item.kind:
		"nisse":
			# A short patrol on one side. The other lane always stays open.
			node.position += item.side * sin(t * 2) * 0.85
			node.position.y += absf(sin(t * 9)) * 0.12
			node.rotation.y += signf(cos(t * 2)) * PI / 2
		"sled":
			# Slide in as the driver approaches and stop short of the far lane.
			node.position += item.side * signf(item.lane) * (1.25 * smoothstep(12, 90, gap) - 1.35)
			node.rotation.y += PI if item.lane > 0 else 0.0
			node.rotation.z = sin(t * 7) * 0.05
		"luggage":
			node.rotation.z = sin(t * 5) * 0.11
		_:
			if item.kind in PICKUPS:
				node.rotation.y += 0.48 * sin(t * 2.2)
				node.rotation.z = 0.09 * sin(t * 3)
				node.position.y += (5.0 if item.kind == "air_clock" else 1.65) + sin(t * 2.5) * 0.18


func tick() -> void:
	bus.slow_factor = 1.0
	ahead.clear()
	for item in game.items:
		var gap: float = item.along - game.offset_now
		if gap > 190:
			break
		if gap < -60 or not item.active:
			continue
		_pose(item, gap)
		if gap > 7 and gap < WARN_AT and item.kind != "air_clock" and (ahead.is_empty() or item.along == ahead[0].along):
			ahead.append(item)
			if not item.warned and item.kind not in PICKUPS and item.kind != "ramp":
				item.warned = true
				game.audio.cue("warning")
				if item.kind == "nisse":
					game._say("nisse_near", item.node)
		# Match pickup reach across the three widths. Hazards still use the body.
		var pad: float = PAD.get(item.kind, 0.45)
		if item.kind in PICKUPS:
			pad = 1.95 - bus.vehicle.width * 0.5
		if game._touches_bus(item.node.position, pad):
			touch(item)


func touch(item: Dictionary) -> void:
	if not item.active or (item.kind == "air_clock" and not bus.airborne):
		return
	var rules: Rules = game.rules
	if item.kind == "snow":
		bus.slow_factor = 0.65
		return
	if item.kind == "ramp":
		if bus.airborne or bus.speed <= 6:
			return
		bus.launch()
		game.audio.cue("ramp")
		game._say("air", bus)
		item.active = false
		return
	item.active = false
	if item.kind in PICKUPS:
		item.node.visible = false
		game.people_view.taken(item)
		game.audio.cue("clock" if item.kind == "air_clock" else item.kind)
		# One choice per fork, even if the driver reverses or drifts across.
		for other in game.items:
			if other.along == item.along:
				other.active = false
				other.node.visible = false
	match item.kind:
		"car":
			game._hit_car(item.node, "parkert bil")
		"cone":
			var cost := rules.cone()
			game._flash("Kjegle!  -%d" % cost if cost > 0 else "Kjegle!", Color("ff9a3d"))
			game.audio.cue("cone")
			bus.speed *= 0.8
			game._knock(item.node)
			game._say("cone", bus)
		"nisse":
			if rules.crash_cooldown <= 0:
				var covered := rules.pass_left > 0
				var lost := rules.crash(Rules.NISSE_PENALTY)
				game._log_crash("nisse", covered)
				bus.speed *= 0.7
				game.shake = 0.6
				if covered:
					saved()
				else:
					game._flash("HO HO HO!  -%d" % lost if lost > 0 else "HO HO HO!", Color("ff5a5a"))
					game._say("nisse_hit", item.node)
			game.audio.cue("nisse")
			game._launch(item.node)
		"coffee":
			game.chatter.remark("coffee")
			bus.boost_left = BOOST_SECONDS
			game._flash("Kaffe! Turbo", Color("ffc27a"))
		"clock", "air_clock":
			game.chatter.remark("clock")
			rules.time_left += Rules.CLOCK_BONUS
			game._flash("+%d sekunder" % Rules.CLOCK_BONUS, Color("6fe39b"))
		"double":
			game._say("double", bus)
			rules.double_left = Rules.DOUBLE_SECONDS
			game._flash("Doble poeng på stopp!", game.GOLD)
		"express":
			rules.express_left = Rules.EXPRESS_SECONDS
			game._flash("Ekspress! Brems til 55", Color("54eaff"))
			game._say("express", bus)
		"pass":
			rules.pass_left = Rules.PASS_SECONDS
			game._flash("Julekort! Rekka er trygg", Color("ff77bb"))
			game._say("pass", bus)
		"luggage", "sled":
			game.audio.cue(item.kind)
			game._say(item.kind, bus)
			game._launch(item.node)
			if bus.rams_cars():
				game.hud.action.burst("ram")
				game._pop(item.pos)
				game._flash("Fri bane!", game.GOLD)
			elif item.kind == "luggage":
				bus.speed *= 0.72
				game._flash("Bagasjekaos!", Color("ff9a3d"))
			else:
				var cost := rules.sled()
				game._flash("Gran på avveie!  -%d" % cost if cost else "Gran på avveie!", Color("ff9a3d"))


func saved() -> void:
	game._flash("Julekort! Rekka er reddet", Color("ff77bb"))
	game.audio.cue("pass")
	game._say("saved", bus)
