extends SceneTree
## NATURE module tool. Chooses where every tree and every roadside decoration stands, and writes
## game/data/nature.json, which game/nature.gd reads. Run it again when a rule or a number in this
## file changes, or when city.glb or the route changes:
##
##   godot --headless --path game --script ../tools/nature_bake.gd
##   godot --headless --path game --script ../tools/nature_bake.gd -- --verify    (checks the file, writes nothing)
##
## Everything comes from fixed rules and route offsets. There is no random number in here, so two
## runs write the same file. Physics rays against city.glb keep every tree and prop off the roads,
## out of the buildings, off the bridges, out of the tunnels and out of the stop zones.
##
## The file holds flat number lists:
##   trees   x, y, z, height, width, kind      kind 0 spruce, 1 pine, 2 birch, 3 street tree, 4 street tree with lights
##   xmas    x, y, z, height, width, style     lights on a spruce from `trees`. style 0 warm white, 1 colours
##   big     x, y, z, height, width            the town Christmas trees (the spruce is in `trees` too)
##   props   one list per kind: x, y, z, yaw, scale, variant

const OUT := "res://data/nature.json"
const LAMPS := "res://data/sky_roadside.json"  # SKY module. Optional: props keep clear of the lamp posts.

const GROUND := 2
const DECK := 4
const ROAD := 8
const WALL := 1

const STEP := 5.0  # Metres between the measured cross sections of the route.
const EDGE_REACH := 30.0
const WATER_Y := 0.45
const STOP_ALONG := 27.0  # PEOPLE module owns the right side of the road this far along, either side of a stop.
const STOP_OUT := 13.0  # And this far outside the road edge.
const TUNNEL_BEFORE := 45.0
const TUNNEL_AFTER := 25.0

# Trees.
const INFILL_FOREST := 3  # Extra young trees round a laser tree that stands in forest.
const INFILL_EDGE := 1  # And round one that has only a few neighbours.
const FOREST_NEIGHBOURS := 3  # Laser trees within 26 m that make a spot "forest".
const ROAD_MARGIN := 0.7  # Free metres between a spruce crown and the road edge.

# Zones, in metres along the route curve.
const ZONES := [
	[0.0, 800.0, "suburb"], [800.0, 1690.0, "tunnel"], [1690.0, 2420.0, "suburb"], [2420.0, 4150.0, "harbour"],
	[4150.0, 5330.0, "centre"], [5330.0, 7300.0, "suburb"], [7300.0, 7850.0, "tunnel"], [7850.0, 11150.0, "forest"],
	[11150.0, 11700.0, "tunnel"], [11700.0, 13950.0, "hills"], [13950.0, 99999.0, "shopping"]]

var space: PhysicsDirectSpaceState3D
var curve := Curve3D.new()
var route := {}
var length := 0.0
var stops := []  # Offsets along the curve.
var tunnels := []  # [from, to] along the curve.

# One entry per STEP metres of route.
var centres := PackedVector3Array()
var rights := PackedVector3Array()
var edge_left := PackedFloat32Array()
var edge_right := PackedFloat32Array()
var on_deck := PackedByteArray()
var route_grid := {}  # Vector2i cell of 40 m -> sample indices.

var trees := PackedFloat32Array()
var xmas := PackedFloat32Array()
var big := PackedFloat32Array()
var props := {}
var taken := {}  # Vector2i cell of 8 m -> [Vector3(x, z, radius)]: props, lamp posts and set pieces.
var crowns := {}  # The same for trees. The radius is the crown of a spruce, or the trunk of a tree with a high crown.
var laser_grid := {}  # Vector2i cell of 26 m -> count of laser trees.
var rays := 0
var why := {}


func _initialize() -> void:
	var verify := OS.get_cmdline_user_args().has("--verify")
	route = JSON.parse_string(FileAccess.get_file_as_string("res://data/route.json"))
	curve.bake_interval = 2.0
	for i in route["path"].size():
		var p: Array = route["path"][i]
		curve.add_point(Vector3(p[0], route["heights"][i] + 0.1, p[1]))
	length = curve.get_baked_length()
	var to_curve: float = length / route["length_m"]
	for s in route["stops"]:
		stops.append(curve.get_closest_offset(Vector3(s["x"], s["y"], s["z"])))
	for t in route["tunnels"]:
		tunnels.append([t[0] * to_curve, t[1] * to_curve])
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
	for i in 4:
		await physics_frame
	space = root.get_world_3d().direct_space_state
	var started := Time.get_ticks_msec()
	_measure_route()
	if verify:
		_verify()
		quit()
		return
	_read_lamps()
	_set_pieces()
	_avenues()
	_laser_trees()
	_roadside()
	_infill()
	_write()
	print("REPORT nature bake: %d trees, %d lit spruces, %d big trees, %d rays, %d ms" % [
		trees.size() / 6, xmas.size() / 6, big.size() / 5, rays, Time.get_ticks_msec() - started])
	var counts := {}
	for kind in props:
		counts[kind] = props[kind].size() / 6
	print("REPORT props ", counts)
	print("REPORT skipped ", why)
	quit()


# ---------------------------------------------------------------- helpers

func _hash(a: float, b: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0)


func _between(low: float, high: float, a: float, b: float) -> float:
	return lerpf(low, high, _hash(a, b))


func _no(reason: String) -> void:
	why[reason] = why.get(reason, 0) + 1


func _ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	rays += 1
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))


func _road_at(x: float, z: float, y: float) -> bool:
	return not _ray(Vector3(x, y + 3.0, z), Vector3(x, y - 3.0, z), ROAD | DECK).is_empty()


## True when something solid is above the spot: a building, a wall, a bridge.
func _roof_at(x: float, z: float, y: float) -> bool:
	return not _ray(Vector3(x, y + 90.0, z), Vector3(x, y + 0.7, z), WALL | DECK).is_empty()


func _ground_y(x: float, z: float, near_y: float, reach := 14.0) -> float:
	var hit := _ray(Vector3(x, near_y + reach, z), Vector3(x, near_y - reach, z), GROUND)
	return hit["position"].y if hit else NAN


## Ground height when the spot is free, or NAN. `clear` metres round it hold no road. `body`
## metres round it hold no wall. The ground may not be steeper than `slope`.
func _spot(x: float, z: float, near_y: float, clear: float, body: float, slope := 0.45) -> float:
	var y := _ground_y(x, z, near_y)
	if is_nan(y) or y < WATER_Y:
		return NAN
	if _road_at(x, z, y) or _roof_at(x, z, y):
		return NAN
	for k in 8:
		var dx := cos(TAU * k / 8.0)
		var dz := sin(TAU * k / 8.0)
		if _road_at(x + dx * clear, z + dz * clear, y):
			return NAN
		if clear > 2.0 and _road_at(x + dx * clear * 0.5, z + dz * clear * 0.5, y):
			return NAN
		if k % 2 == 0:
			if _roof_at(x + dx * body, z + dz * body, y):
				return NAN
			var beside := _ground_y(x + dx * 1.5, z + dz * 1.5, y, 6.0)
			if is_nan(beside) or absf(beside - y) > slope * 1.5:
				return NAN
	return y


func _cell(x: float, z: float, size: float) -> Vector2i:
	return Vector2i(floori(x / size), floori(z / size))


func _take(x: float, z: float, radius: float) -> void:
	var key := _cell(x, z, 8.0)
	if not taken.has(key):
		taken[key] = []
	taken[key].append(Vector3(x, z, radius))


func _is_taken(x: float, z: float, radius: float) -> bool:
	return _hits(taken, x, z, radius, 1.0)


## True when a tree stands within `radius` plus `share` of its own radius.
func _tree_close(x: float, z: float, radius: float, share: float) -> bool:
	return _hits(crowns, x, z, radius, share)


func _hits(grid: Dictionary, x: float, z: float, radius: float, share: float) -> bool:
	var key := _cell(x, z, 8.0)
	var reach := ceili((radius + 6.0) / 8.0)
	for cx in range(key.x - reach, key.x + reach + 1):
		for cz in range(key.y - reach, key.y + reach + 1):
			for other in grid.get(Vector2i(cx, cz), []):
				if Vector2(other.x - x, other.y - z).length() < other.z * share + radius:
					return true
	return false


func _zone(s: float) -> String:
	for zone in ZONES:
		if s >= zone[0] and s < zone[1]:
			return zone[2]
	return "suburb"


func _in_tunnel(s: float) -> bool:
	for t in tunnels:
		if s > t[0] - TUNNEL_BEFORE and s < t[1] + TUNNEL_AFTER:
			return true
	return false


func _sample(s: float) -> int:
	return clampi(roundi(s / STEP), 0, centres.size() - 1)


## Distance from the route centre to the road edge, or -1 at a junction or an open square.
## The widest of three cross sections counts, so a prop never stands in a lay-by.
func _edge_at(s: float, side: float) -> float:
	var i := _sample(s)
	var widest := 0.0
	for k in [i - 1, i, i + 1]:
		var j := clampi(k, 0, centres.size() - 1)
		var e := edge_right[j] if side > 0.0 else edge_left[j]
		if e < 0.0:
			return -1.0
		widest = maxf(widest, e)
	return widest


## Signed turn of the route round `s`, in radians over 60 m. Positive turns to the right.
func _turn(s: float) -> float:
	var a := curve.sample_baked(clampf(s - 30.0, 0.0, length))
	var b := curve.sample_baked(clampf(s, 0.0, length))
	var c := curve.sample_baked(clampf(s + 30.0, 0.0, length))
	var first := Vector2(b.x - a.x, b.z - a.z)
	var second := Vector2(c.x - b.x, c.z - b.z)
	return first.angle_to(second)


## True on the inside of a bend, where a tall thing would hide the road ahead.
func _inside_bend(s: float, side: float) -> bool:
	var worst := 0.0
	for ahead in [0.0, 30.0, 60.0]:
		var turn := _turn(s + ahead)
		if absf(turn) > absf(worst):
			worst = turn
	return absf(worst) > 0.2 and signf(worst) == signf(side)


func _in_stop_zone(s: float, side: float, out: float, edge: float) -> bool:
	if side < 0.0:
		return false
	for stop in stops:
		if absf(s - stop) < STOP_ALONG and out < edge + STOP_OUT:
			return true
	return false


func _prop(kind: String, at: Vector3, yaw: float, scale: float, variant: int, radius: float) -> void:
	# A set-piece offset or bend can move the final position into a stop.
	# Test the rounded coordinates that are actually written to the game.
	var near := _nearest(snappedf(at.x, 0.01), snappedf(at.z, 0.01))
	if not near.is_empty() and absf(centres[near[0]].y - at.y) < 6.0:
		var edge: float = edge_right[near[0]] if near[1] > 0.0 else edge_left[near[0]]
		if _in_stop_zone(near[0] * STEP, signf(near[1]), absf(near[1]), maxf(edge, 0.0)):
			_no("prop in stop zone")
			return
	if not props.has(kind):
		props[kind] = PackedFloat32Array()
	props[kind].append_array(PackedFloat32Array([at.x, at.y, at.z, yaw, scale, variant]))
	_take(at.x, at.z, radius)


func _tree(at: Vector3, height: float, width: float, kind: int) -> void:
	trees.append_array(PackedFloat32Array([at.x, at.y, at.z, height, width, kind]))
	var key := _cell(at.x, at.z, 8.0)
	if not crowns.has(key):
		crowns[key] = []
	crowns[key].append(Vector3(at.x, at.z, width * 0.5 if kind == 0 else 0.5))


# ---------------------------------------------------------------- the route

func _measure_route() -> void:
	var s := 0.0
	while s <= length:
		var centre := curve.sample_baked(s)
		var right := (curve.sample_baked(minf(s + 2.0, length)) - curve.sample_baked(maxf(s - 2.0, 0.0))).normalized().cross(Vector3.UP).normalized()
		var i := centres.size()
		centres.append(centre)
		rights.append(right)
		var deck := not _ray(centre + Vector3.UP * 2.0, centre - Vector3.UP * 2.5, DECK).is_empty()
		on_deck.append(1 if deck else 0)
		edge_left.append(_edge(centre, -right))
		edge_right.append(_edge(centre, right))
		var key := _cell(centre.x, centre.z, 40.0)
		if not route_grid.has(key):
			route_grid[key] = []
		route_grid[key].append(i)
		s += STEP


func _edge(centre: Vector3, out: Vector3) -> float:
	var misses := 0
	var d := 1.0
	while d <= EDGE_REACH:
		var p := centre + out * d
		if _ray(Vector3(p.x, centre.y + 2.5, p.z), Vector3(p.x, centre.y - 2.5, p.z), ROAD | DECK).is_empty():
			misses += 1
			if misses == 3:
				return d - 1.0
		else:
			misses = 0
		d += 0.5
	return -1.0


## The nearest cross section of the route within 60 m: [index, signed metres to the right of the centre], or [].
func _nearest(x: float, z: float) -> Array:
	var key := _cell(x, z, 40.0)
	var best := -1
	var best_d := 60.0 * 60.0
	for cx in range(key.x - 2, key.x + 3):
		for cz in range(key.y - 2, key.y + 3):
			for i in route_grid.get(Vector2i(cx, cz), []):
				var d := Vector2(centres[i].x - x, centres[i].z - z).length_squared()
				if d < best_d:
					best_d = d
					best = i
	if best < 0:
		return []
	var offset := Vector3(x - centres[best].x, 0.0, z - centres[best].z)
	return [best, offset.dot(rights[best])]


func _read_lamps() -> void:
	if not FileAccess.file_exists(LAMPS):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(LAMPS))
	if not (data is Dictionary) or not data.has("rows"):
		return
	var count := 0
	for row in data["rows"]:
		if fmod(row[0] + 0.5, 40.0) > 1.0:
			continue  # SKY uses the rows at multiples of 40 m.
		for side in [2, 3]:
			# A side ends with: kind, x, y, z. Kind 1 and 2 are posts.
			if row.size() > side and row[side] is Array and row[side].size() >= 6 and int(row[side][-4]) in [1, 2]:
				_take(row[side][-3], row[side][-1], 1.6)
				count += 1
	print("REPORT lamp posts to keep clear of: ", count)


# ---------------------------------------------------------------- trees from the laser data

func _laser_trees() -> void:
	for tree in route["trees"]:
		var key := _cell(tree[0], tree[1], 26.0)
		laser_grid[key] = laser_grid.get(key, 0) + 1
	for tree in route["trees"]:
		var x: float = tree[0]
		var z: float = tree[1]
		var height: float = tree[2]
		var y: float = tree[3]
		var placed := _fit_tree(x, z, y, height, -1)
		if placed.is_empty():
			continue
		_tree(Vector3(x, y, z), placed[0], placed[1], placed[2])


func _neighbours(x: float, z: float) -> int:
	var key := _cell(x, z, 26.0)
	var count := -1
	for cx in range(key.x - 1, key.x + 2):
		for cz in range(key.y - 1, key.y + 2):
			count += laser_grid.get(Vector2i(cx, cz), 0)
	return count / 3  # Nine cells of 26 m are about three circles of 26 m.


## Species, crown width and road clearance for a tree. Returns [height, width, kind], or [] when the
## tree cannot stand there. `force` is a kind, or -1 to choose one.
func _fit_tree(x: float, z: float, y: float, height: float, force: int) -> Array:
	if _road_at(x, z, y):
		_no("tree on a road")
		return []
	if _roof_at(x, z, y):
		_no("tree under a roof")
		return []
	if _is_taken(x, z, 0.4):
		_no("tree on a prop")
		return []
	if _tree_close(x, z, 0.5, 0.3):
		_no("tree too close to a neighbour")
		return []
	var near := _nearest(x, z)
	var room := 999.0  # Metres from the trunk to the edge of the route road.
	var inside := false
	var s := 0.0
	if not near.is_empty():
		var i: int = near[0]
		var side := signf(near[1])
		s = i * STEP
		if absf(centres[i].y - y) < 6.0:
			var edge := edge_right[i] if side > 0.0 else edge_left[i]
			if edge < 0.0:
				edge = 9.0
			room = absf(near[1]) - edge
			inside = _inside_bend(s, side)
			if _in_stop_zone(s, side, absf(near[1]), edge):
				_no("tree in a stop zone")
				return []
			if _in_tunnel(s) and absf(near[1]) < 14.0:
				_no("tree at a tunnel mouth")
				return []
	# No evergreen infill across the exposed commercial forecourts or
	# between the ferry terminal and the railway station.
	if not near.is_empty() and ((s > 3690 and s < 4130) or (s > 15420 and s < 16620)) and absf(near[1]) < 32:
		if force in [0,1]:
			return []
		if force < 0:
			force = 2
	var kind := force if force >= 0 else _species(x, z, height, s, near.is_empty(), room, inside)
	var width := _crown(x, z, height, kind)
	if kind == 0:
		var free := room - ROAD_MARGIN
		if width * 0.5 > free:
			if free < maxf(width * 0.27, 0.8):
				_no("spruce too close to the route")
				return []
			width = free * 2.0
		# Other roads: the crown may not lie on them.
		for k in 6:
			var dx := cos(TAU * k / 6.0) * width * 0.45
			var dz := sin(TAU * k / 6.0) * width * 0.45
			if _road_at(x + dx, z + dz, y):
				_no("spruce crown on a road")
				return []
	else:
		if room < 0.9:
			_no("trunk too close to the route")
			return []
		width = minf(width, (room + 1.6) * 2.0)
	return [height, snappedf(width, 0.01), kind]


func _species(x: float, z: float, height: float, s: float, far_from_route: bool, room: float, inside: bool) -> int:
	var pick := _hash(x * 0.37, z * 0.53)
	var zone := _zone(s)
	if zone == "centre" and not far_from_route:
		if pick < 0.12 and height < 14.0:
			return 0
		return 3 if pick < 0.85 else 2
	# Stands: slow noise decides which conifer rules the hill.
	var stand := 0.5 + 0.5 * sin(x * 0.011 + sin(z * 0.007) * 2.0) * cos(z * 0.013 + 1.3)
	var birch := 0.2
	if _neighbours(x, z) < FOREST_NEIGHBOURS:
		birch = 0.42  # Gardens and road sides have more leaf trees.
	if inside and room < 9.0:
		birch = 0.75  # A bare tree does not hide the road in a bend.
	if height > 21.0:
		birch = 0.04
	if pick < birch:
		return 3 if (zone == "suburb" or zone == "shopping") and _hash(x, z * 1.7) < 0.3 else 2
	if inside and room < 9.0:
		return 1 if height >= 7.0 else 2
	var pine := clampf(0.12 + 0.65 * stand, 0.1, 0.75)
	if height >= 7.0 and _hash(x * 1.3, z * 0.71) < pine:
		return 1
	return 0


func _crown(x: float, z: float, height: float, kind: int) -> float:
	var vary := _between(0.86, 1.14, x * 0.91, z * 1.13)
	match kind:
		0:
			return height * clampf(0.46 - 0.007 * height, 0.25, 0.44) * vary
		1:
			return clampf(height * 0.36 + 1.2, 2.5, 9.5) * vary
	return clampf(height * 0.5 + 0.8, 2.6, 10.0) * vary


## Young trees round the laser trees, so the forest closes up.
func _infill() -> void:
	var laser_count: int = route["trees"].size()
	for n in laser_count:
		var tree: Array = route["trees"][n]
		var x: float = tree[0]
		var z: float = tree[1]
		var near := _nearest(x, z)
		if not near.is_empty() and _zone(near[0] * STEP) == "centre":
			continue
		var crowd := _neighbours(x, z)
		var extra := INFILL_FOREST if crowd >= FOREST_NEIGHBOURS else (INFILL_EDGE if crowd >= 1 else 0)
		for k in extra:
			var angle := _hash(x + k * 3.1, z) * TAU
			var reach := _between(2.6, 6.2, x, z + k * 7.7)
			var px := x + cos(angle) * reach
			var pz := z + sin(angle) * reach
			var y := _ground_y(px, pz, tree[3], 8.0)
			if is_nan(y) or y < WATER_Y:
				_no("infill without ground")
				continue
			var height: float = clampf(tree[2] * _between(0.4, 0.95, px, pz), 2.6, 22.0)
			var placed := _fit_tree(px, pz, y, height, -1)
			if placed.is_empty():
				continue
			_tree(Vector3(px, y, pz), placed[0], placed[1], placed[2])


# ---------------------------------------------------------------- roadside decoration

## A free spot beside the road at offset `s`: {"at", "out", "along"} or {}.
## `out_by` is metres outside the road edge. `tall` things stay off the inside of bends.
func _beside(s: float, side: float, out_by: float, clear: float, body: float, tall := false) -> Dictionary:
	if s < 8.0 or s > length - 4.0 or _in_tunnel(s):
		_no("prop in a tunnel")
		return {}
	var i := _sample(s)
	if on_deck[i] == 1:
		_no("prop on a bridge")
		return {}
	var edge := _edge_at(s, side)
	if edge < 0.0:
		_no("prop at a junction")
		return {}
	if tall and out_by < 9.0 and _inside_bend(s, side):
		_no("tall prop inside a bend")
		return {}
	if _in_stop_zone(s, side, edge + out_by, edge):
		_no("prop in a stop zone")
		return {}
	var centre := curve.sample_baked(s)
	var right := (curve.sample_baked(minf(s + 2.0, length)) - curve.sample_baked(maxf(s - 2.0, 0.0))).normalized().cross(Vector3.UP).normalized()
	var out := right * side
	var p := centre + out * (edge + out_by)
	var y := _spot(p.x, p.z, centre.y, clear, body)
	if is_nan(y):
		_no("prop spot not free")
		return {}
	if absf(y - centre.y) > 4.5:
		_no("prop far above or below the road")
		return {}
	if _is_taken(p.x, p.z, body) or _tree_close(p.x, p.z, body, 1.0):
		_no("prop spot taken")
		return {}
	return {"at": Vector3(p.x, y, p.z), "out": out, "along": out.cross(Vector3.UP) * -side}


func _face(dir: Vector3) -> float:
	return atan2(dir.x, dir.z)


func _sides(mode: String, n: int) -> Array:
	match mode:
		"both":
			return [-1.0, 1.0]
		"left":
			return [-1.0]
		"right":
			return [1.0]
	return [-1.0] if n % 2 == 0 else [1.0]


## One prop every `every` metres in the zones named in `zones`.
func _row(kind: String, zones: Array, every: float, phase: float, mode: String, out_low: float, out_high: float,
		scale_low: float, scale_high: float, variants: int, radius: float, tall := false, turn := 0.0) -> void:
	var n := 0
	var s := phase
	while s < length:
		n += 1
		if _zone(s) in zones:
			for side in _sides(mode, n):
				var out_by := _between(out_low, out_high, s, side * 3.0)
				var spot := _beside(s, side, out_by, radius + 0.6, radius, tall)
				if spot.is_empty():
					continue
				var yaw := _face(-spot["out"]) + turn + _between(-0.25, 0.25, s * 1.7, side)
				_prop(kind, spot["at"], yaw, _between(scale_low, scale_high, s, side * 5.0), int(_hash(s, side * 9.0) * variants), radius)
		s += every


## A lit spruce: a tree and a string of lights.
func _lit_spruce(s: float, side: float, out_by: float, height: float, style: int) -> bool:
	var width := height * 0.5
	var spot := _beside(s, side, out_by, width * 0.5 + 0.7, width * 0.5 + 0.3, true)
	if spot.is_empty():
		return false
	var at: Vector3 = spot["at"]
	_tree(at, height, width, 0)
	xmas.append_array(PackedFloat32Array([at.x, at.y, at.z, height, width, style]))
	return true


func _roadside() -> void:
	# Snow sticks on the lamp line, half way between two lamps. Not in town.
	_row("pole", ["suburb", "harbour", "forest", "hills", "shopping"], 40.0, 20.0, "both", 0.9, 1.1, 1.0, 1.0, 1, 0.25)

	# The centre: lit street trees on the lamp line, benches, lanterns, small lit spruces.
	var s := 20.0
	var n := 0
	while s < length:
		n += 1
		var zone := _zone(s)
		if zone == "centre" or (zone == "shopping" and s > 15600.0):
			for side in [-1.0, 1.0]:
				var spot := _beside(s, side, 1.5, 1.0, 0.7)
				if spot.is_empty():
					continue
				var height := _between(6.4, 8.2, s, side)
				_tree(spot["at"], height, _between(3.6, 4.4, s * 2.0, side), 4)
		s += 40.0
	_row("bench", ["centre"], 80.0, 40.0, "both", 2.6, 3.2, 1.0, 1.0, 1, 1.1)
	_row("lantern", ["harbour"], 40.0, 40.0, "both", 2.8, 3.4, 1.0, 1.1, 1, 0.5)
	_row("lantern", ["suburb", "hills"], 120.0, 60.0, "alt", 3.0, 3.6, 1.0, 1.1, 1, 0.5)
	_row("lantern", ["shopping"], 40.0, 40.0, "both", 2.6, 3.2, 1.0, 1.15, 1, 0.5)
	_row("bench", ["harbour", "suburb", "shopping"], 200.0, 100.0, "alt", 3.2, 4.0, 1.0, 1.0, 1, 1.1)

	# Lit spruces. Colours in the gardens, warm white in town and at the shops.
	s = 30.0
	n = 0
	while s < length:
		n += 1
		var zone := _zone(s)
		var side := -1.0 if n % 2 == 0 else 1.0
		var pick := _hash(s, 4.2)
		if zone == "suburb" or zone == "hills":
			if n % 3 == 0:
				_lit_spruce(s, side, _between(5.0, 9.0, s, 1.0), _between(3.0, 5.2, s, 2.0), 1)
		elif zone == "centre":
			if n % 2 == 0:
				_lit_spruce(s, side, _between(3.4, 4.6, s, 1.0), _between(2.6, 3.6, s, 2.0), 0)
		elif zone == "harbour":
			if n % 4 == 0:
				_lit_spruce(s, side, _between(5.0, 8.0, s, 1.0), _between(3.5, 5.5, s, 2.0), 0)
		elif zone == "shopping":
			for both in [-1.0, 1.0]:
				_lit_spruce(s + (15.0 if both > 0.0 else 0.0), both, _between(4.2, 5.4, s, both), _between(3.6, 5.0, s, both * 2.0), 0 if pick < 0.7 else 1)
		elif zone == "forest":
			# A row of five lit trees every 600 m, where nothing else is.
			if n % 20 == 5:
				for k in 5:
					_lit_spruce(s + k * 11.0, side, 6.5, _between(4.0, 6.0, s, k), 0)
		s += 30.0

	# Gardens: snowmen that look at the road, sleds, presents, fences.
	_row("snowman", ["suburb", "hills"], 130.0, 55.0, "alt", 4.0, 7.5, 0.9, 1.25, 2, 0.9)
	_row("snowman", ["forest", "harbour"], 520.0, 260.0, "alt", 4.0, 6.0, 1.0, 1.4, 2, 0.9)
	_row("snowman", ["centre", "shopping"], 170.0, 95.0, "alt", 3.2, 4.5, 0.9, 1.2, 2, 0.9)
	_row("sled", ["suburb", "hills"], 130.0, 58.5, "alt", 5.0, 8.5, 1.0, 1.0, 2, 0.8, false, 1.2)
	_row("present", ["suburb", "hills"], 190.0, 140.0, "alt", 4.0, 6.0, 1.0, 1.6, 6, 0.6)
	_fences()

	# Shops: big presents, candy canes and nutcrackers.
	_row("present", ["shopping", "centre"], 60.0, 50.0, "alt", 3.2, 4.4, 1.6, 2.6, 6, 0.9)
	_row("present", ["shopping", "centre"], 60.0, 51.6, "alt", 3.6, 4.2, 1.1, 1.6, 6, 0.6)
	_row("cane", ["shopping"], 40.0, 5.0, "both", 3.0, 3.4, 1.0, 1.2, 2, 0.4)
	_row("cane", ["centre"], 120.0, 65.0, "both", 2.4, 2.8, 0.8, 0.9, 2, 0.4)
	_row("nutcracker", ["shopping"], 240.0, 110.0, "both", 3.4, 3.8, 1.0, 1.0, 1, 0.8)

	# Forest edge: reindeer in small herds, rocks, young spruces close to the road.
	s = 130.0
	n = 0
	while s < length:
		n += 1
		var zone := _zone(s)
		var side := -1.0 if n % 2 == 0 else 1.0
		if zone == "forest" or zone == "hills" or (zone == "harbour" and n % 2 == 0):
			var herd := 2 + int(_hash(s, 7.0) * 3.0)
			for k in herd:
				var spot := _beside(s + k * 3.4 + _between(-1.0, 1.0, s, k), side, _between(7.0, 13.0, s, k * 2.0), 1.4, 0.9)
				if spot.is_empty():
					continue
				var look: Vector3 = (-spot["out"]).rotated(Vector3.UP, _between(-1.3, 1.3, s, k * 3.0))
				_prop("reindeer", spot["at"], _face(look), _between(0.9, 1.15, s, k), 0, 0.9)
		s += 230.0
	_row("rock", ["forest", "hills", "harbour"], 150.0, 75.0, "alt", 5.0, 11.0, 0.8, 1.5, 3, 1.8)
	_row("rock", ["forest", "hills"], 150.0, 81.0, "alt", 6.0, 12.0, 0.6, 1.0, 3, 1.4)
	_young_spruces()
	_stops()


## Runs of fence along the road in the suburbs, a little way into the gardens.
func _fences() -> void:
	var s := 95.0
	var n := 0
	while s < length:
		n += 1
		var zone := _zone(s)
		if zone == "suburb" or zone == "hills":
			var side := -1.0 if n % 2 == 0 else 1.0
			var count := 5 + int(_hash(s, 2.0) * 4.0)
			for k in count:
				var spot := _beside(s + k * 2.42, side, 3.3, 0.8, 0.5)
				if spot.is_empty():
					continue
				var along: Vector3 = spot["along"]
				_prop("fence", spot["at"], atan2(-along.z, along.x), 1.0, 0, 0.5)
		s += 170.0


## Groups of young spruces beside the road, where the laser data has nothing.
func _young_spruces() -> void:
	var s := 45.0
	var n := 0
	while s < length:
		n += 1
		var zone := _zone(s)
		if zone in ["forest", "hills", "harbour", "suburb"]:
			for side in [-1.0, 1.0]:
				var chance := 0.75 if zone == "forest" else (0.55 if zone == "hills" else 0.3)
				if _hash(s, side * 2.7) > chance:
					continue
				var group := 2 + int(_hash(s, side * 6.1) * 4.0)
				for k in group:
					var along_by := _between(-9.0, 9.0, s + k, side)
					var out_by := _between(5.0, 17.0, s, side + k * 1.9)
					var height := _between(2.8, 9.5, s * 1.3, k + side)
					var width := _crown(s, k, height, 0)
					var spot := _beside(s + along_by, side, out_by, width * 0.5 + 0.7, 0.6, true)
					if spot.is_empty():
						continue
					var at: Vector3 = spot["at"]
					_tree(at, height, width, 0)
		s += 55.0


## Opposite every stop: a bench, a lantern and a pile of presents. PEOPLE owns the stop side.
func _stops() -> void:
	for stop in stops:
		var s: float = stop
		var bench := _beside(s - 3.0, -1.0, 3.2, 1.2, 1.1)
		if not bench.is_empty():
			_prop("bench", bench["at"], _face(-bench["out"]), 1.0, 0, 1.1)
		var lantern := _beside(s + 1.0, -1.0, 3.0, 0.8, 0.5)
		if not lantern.is_empty():
			_prop("lantern", lantern["at"], _face(-lantern["out"]), 1.1, 0, 0.5)
		for k in 3:
			var spot := _beside(s + 3.4 + k * 1.3, -1.0, 3.2 + (k % 2) * 0.9, 0.8, 0.5)
			if not spot.is_empty():
				_prop("present", spot["at"], _hash(s, k) * TAU, _between(1.0, 1.8, s, k), int(_hash(s, k * 3.0) * 6.0), 0.5)


## The town Christmas trees, with presents, lanterns, benches and snowmen round them.
func _set_pieces() -> void:
	# Torvet, the square beside the stop Rådhuset. The menu camera looks at this stop.
	_big_tree(Vector3(2341.7, 8.0, -2451.7), 21.0)
	# The finish at Sørlandssenteret.
	var end := curve.sample_baked(length - 70.0)
	var right := (curve.sample_baked(length - 68.0) - curve.sample_baked(length - 72.0)).normalized().cross(Vector3.UP)
	_big_tree(end - right * 26.0, 16.0)


func _big_tree(wish: Vector3, height: float) -> void:
	var width := height * 0.42
	var found := false
	var at := wish
	# Search outward from the wished spot for a place with room.
	for ring in 22:
		for k in maxi(ring * 6, 1):
			var angle := TAU * k / maxf(ring * 6.0, 1.0)
			var x := wish.x + cos(angle) * ring * 2.5
			var z := wish.z + sin(angle) * ring * 2.5
			var y := _spot(x, z, wish.y, width * 0.5 + 4.5, width * 0.5 + 3.0, 0.25)
			if not is_nan(y):
				at = Vector3(x, y, z)
				found = true
				break
		if found:
			break
	if not found:
		_no("big tree without room")
		return
	print("REPORT big tree at ", at)
	_tree(at, height, width, 0)
	_take(at.x, at.z, width * 0.5 + 0.4)
	big.append_array(PackedFloat32Array([at.x, at.y, at.z, height, width]))
	var ring_r := width * 0.5 + 0.9
	for k in 11:
		var angle := TAU * k / 11.0 + 0.2
		var reach := ring_r + _between(0.0, 1.1, k, height)
		_piece("present", at, angle, reach, _hash(k, 3.0) * TAU, _between(1.6, 3.0, k, 1.0), int(_hash(k, 5.0) * 6.0), 0.7)
	for k in 4:
		_piece("lantern", at, TAU * k / 4.0 + 0.78, ring_r + 3.2, 0.0, 1.2, 0, 0.5)
	for k in 3:
		var angle := TAU * k / 3.0 + 1.9
		_piece("bench", at, angle, ring_r + 4.6, angle + PI, 1.0, 0, 1.1, true)
	_piece("snowman", at, 0.5, ring_r + 2.4, 0.5, 1.3, 1, 0.9, true)
	_piece("snowman", at, 3.4, ring_r + 2.8, 3.4, 1.1, 0, 0.9, true)
	_piece("nutcracker", at, 2.4, ring_r + 2.2, 2.4, 1.0, 0, 0.8, true)
	_piece("nutcracker", at, 5.3, ring_r + 2.2, 5.3, 1.0, 0, 0.8, true)
	_piece("sled", at, 4.4, ring_r + 2.0, 1.0, 1.0, 0, 0.8)


## One prop of a set piece, `reach` metres from `centre` at `angle`. `outward` turns it to look away from the tree.
func _piece(kind: String, centre: Vector3, angle: float, reach: float, yaw: float, scale: float, variant: int,
		radius: float, outward := false) -> void:
	var x := centre.x + sin(angle) * reach
	var z := centre.z + cos(angle) * reach
	var y := _spot(x, z, centre.y, radius + 0.4, radius, 0.3)
	if is_nan(y) or _hits(taken, x, z, radius, 0.0):
		_no("set piece prop without room")
		return
	_prop(kind, Vector3(x, y, z), angle if outward else yaw, scale, variant, radius)


# ---------------------------------------------------------------- output

func _numbers(list: PackedFloat32Array) -> Array:
	var out := []
	out.resize(list.size())
	for i in list.size():
		out[i] = snappedf(list[i], 0.01)
	return out


func _write() -> void:
	var data := {"version": 1, "trees": _numbers(trees), "xmas": _numbers(xmas), "big": _numbers(big), "props": {}}
	for kind in props:
		data["props"][kind] = _numbers(props[kind])
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


## Reads the file back and tests every tree and prop again, with a denser pattern than the bake.
func _verify() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OUT))
	var bad := {"tree trunk on road": 0, "tree under roof": 0, "spruce crown on route": 0, "prop on road": 0,
		"prop under roof": 0, "prop in stop zone": 0, "prop in tunnel": 0, "prop on bridge": 0, "below water": 0}
	var list: Array = data["trees"]
	for i in range(0, list.size(), 6):
		var x: float = list[i]
		var y: float = list[i + 1]
		var z: float = list[i + 2]
		if _road_at(x, z, y):
			bad["tree trunk on road"] += 1
		if _roof_at(x, z, y):
			bad["tree under roof"] += 1
		if y < WATER_Y:
			bad["below water"] += 1
		if int(list[i + 5]) == 0:
			var near := _nearest(x, z)
			if not near.is_empty() and absf(centres[near[0]].y - y) < 6.0:
				var edge: float = edge_right[near[0]] if near[1] > 0.0 else edge_left[near[0]]
				if edge > 0.0 and absf(near[1]) - list[i + 4] * 0.5 < edge:
					bad["spruce crown on route"] += 1
	var total := 0
	for kind in data["props"]:
		var items: Array = data["props"][kind]
		for i in range(0, items.size(), 6):
			total += 1
			var x: float = items[i]
			var y: float = items[i + 1]
			var z: float = items[i + 2]
			var hit := false
			for k in 9:
				var reach := 0.0 if k == 8 else 0.6
				if _road_at(x + cos(TAU * k / 8.0) * reach, z + sin(TAU * k / 8.0) * reach, y):
					hit = true
			if hit:
				bad["prop on road"] += 1
				print("REPORT on road: ", kind, " ", Vector3(x, y, z))
			if _roof_at(x, z, y):
				bad["prop under roof"] += 1
			if y < WATER_Y:
				bad["below water"] += 1
			var near := _nearest(x, z)
			if not near.is_empty() and absf(centres[near[0]].y - y) < 6.0:
				var s: float = near[0] * STEP
				var edge: float = edge_right[near[0]] if near[1] > 0.0 else edge_left[near[0]]
				if _in_stop_zone(s, signf(near[1]), absf(near[1]), maxf(edge, 0.0)):
					bad["prop in stop zone"] += 1
					print("REPORT in stop zone: ", kind, " ", i / 6, " ", Vector3(x, y, z))
				if _in_tunnel(s) and absf(near[1]) < 20.0:
					bad["prop in tunnel"] += 1
				if on_deck[near[0]] == 1 and absf(near[1]) < 12.0:
					bad["prop on bridge"] += 1
	print("REPORT nature verify: %d trees, %d props, problems %s" % [list.size() / 6, total, bad])

## Pollarded avenues at Lund, Oddemarka and the campus, with shorter rows on
## the central reservation and by the mall. Respect the normal shelter exclusions.
func _avenues() -> void:
	var count := 0
	for row in [[4600,4900,-10,16],[4775,4870,10,15],[6040,6290,-10,13],
			[6270,6520,-11,12],[6620,7000,-12,14],[6670,7050,12,13],
			[7070,7180,-13,15],[16060,16185,-12,15],[16340,16510,13,18]]:
		for m in range(row[0],row[1],row[3]):
			var s: float = m*length/float(route.length_m)
			var i := roundi(s/STEP)
			var p: Vector3 = curve.sample_baked(s) + rights[i]*float(row[2])
			var y := _ground_y(p.x,p.z,p.y,5)
			if is_nan(y) or absf(y-p.y)>1.8:
				continue
			var fit := _fit_tree(p.x,p.z,y,8.5+1.8*sin(m),3)
			if fit.is_empty():
				continue
			_tree(Vector3(p.x,y,p.z),fit[0],fit[1],3)
			count += 1
	print("Avenue trees: ",count)
