extends "nature_bake.gd"
## Second layer of planting, independent of the measured trees and existing prop file.
## Reuse the nature bake's raycasts, road margins, bend checks and stop exclusion.

const GROVES := "res://data/groves.json"
var random := RandomNumberGenerator.new()
var outcrops := PackedFloat32Array()

func _initialize() -> void:
	random.seed = 2412
	route = JSON.parse_string(FileAccess.get_file_as_string("res://data/route.json"))
	curve.bake_interval = 2.0
	for i in route.path.size():
		curve.add_point(Vector3(route.path[i][0], route.heights[i] + 0.1, route.path[i][1]))
	length = curve.get_baked_length()
	for stop in route.stops:
		stops.append(curve.get_closest_offset(Vector3(stop.x, stop.y, stop.z)))
	for tube in route.tunnels:
		tunnels.append([tube[0] * length / route.length_m, tube[1] * length / route.length_m])
	var city: Node3D = load("res://assets/city.glb").instantiate()
	root.add_child(city)
	for body in city.find_children("*", "StaticBody3D", true, false):
		var label := String(body.get_parent().name) + String(body.name)
		if label.contains("span_deck"):
			body.collision_layer = DECK
		elif label.contains("roads"):
			body.collision_layer = ROAD
		elif label.contains("ground"):
			body.collision_layer = GROUND
	await physics_frame
	await physics_frame
	space = root.get_world_3d().direct_space_state
	_measure_route()
	_read_lamps()
	var existing: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OUT))
	var old: Array = existing.trees
	for i in range(0, old.size(), 6):
		_tree(Vector3(old[i], old[i + 1], old[i + 2]), old[i + 3], old[i + 4], int(old[i + 5]))
	trees.clear() # Retain only the crown exclusion grid.
	for list in existing.props.values():
		for i in range(0, list.size(), 6):
			_take(list[i], list[i + 2], 1.6)
	for i in centres.size():
		if on_deck[i] or _in_tunnel(i * STEP) or _zone(i * STEP) == "centre":
			continue
		for side in [-1, 1]:
			if random.randf() < 0.29:
				_grove(i, side)
			if random.randf() < 0.21:
				_rock(i, side)
	var file := FileAccess.open(GROVES, FileAccess.WRITE)
	file.store_string(JSON.stringify({"trees": _numbers(trees), "xmas": _numbers(xmas), "rocks": _numbers(outcrops)}))
	print("Groves: %d trees, %d strings, %d outcrops" % [trees.size() / 6, xmas.size() / 6, outcrops.size() / 6])
	quit()


func _grove(i: int, side: int) -> void:
	var dist := 13.0 + 107.0 * pow(random.randf(), 1.6)
	var centre := centres[i] + rights[i] * side * dist
	var mature := random.randf_range(8, 21)
	for j in random.randi_range(7, 22):
		var p := centre + Vector3(random.randfn(0, 9), 0, random.randfn(0, 8))
		var y := _ground_y(p.x, p.z, p.y, 60)
		if is_nan(y) or y < WATER_Y or _tree_close(p.x, p.z, 1.6, 0.72):
			continue
		var height := mature * random.randf_range(0.31, 1.08)
		var kind := 0 if random.randf() < 0.84 else random.randi_range(1, 2)
		var fit := _fit_tree(p.x, p.z, y, height, kind)
		if fit.is_empty():
			continue
		var near := _nearest(p.x, p.z)
		if not near.is_empty() and absf(near[1]) < 12.5:
			continue
		_tree(Vector3(p.x, y, p.z), height, fit[1], kind)
		if kind == 0 and height > 5 and dist < 47 and random.randf() < 0.105:
			xmas.append_array(PackedFloat32Array([p.x, y, p.z, height, fit[1], random.randi_range(0, 1)]))


func _rock(i: int, side: int) -> void:
	var radius := random.randf_range(1.6, 6.0)
	var at := centres[i] + rights[i] * side * random.randf_range(13 + radius, 52)
	if _is_taken(at.x, at.z, radius):
		return
	var y := _spot(at.x, at.z, at.y, radius, radius, 0.85)
	if is_nan(y):
		return
	var near := _nearest(at.x, at.z)
	if not near.is_empty():
		var s: float = near[0] * STEP
		if _in_tunnel(s) or _in_stop_zone(s, signf(near[1]), absf(near[1]), _edge_at(s, signf(near[1])) + radius):
			return
		if absf(near[1]) < 10.0 + radius:
			return
	_take(at.x, at.z, radius * 0.72)
	outcrops.append_array(PackedFloat32Array([at.x, y, at.z, random.randf() * TAU, radius, radius * random.randf_range(0.45, 1.35)]))
