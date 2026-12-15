extends SceneTree
## SKY module tool. Measures the road beside the route and writes game/data/sky_roadside.json, which
## game/sky.gd reads to place street lamps and garlands. Run it again only if city.glb or the route changes:
##
##   godot --headless --path game --script ../tools/sky_roadside.gd
##
## Every 20 m along the route, and for the left and the right side, one row holds:
##   edge    metres from the route centre to the road edge (-1: no edge within reach, for example a junction)
##   facade  metres from the route centre to the first building wall, 5 m above the road (-1: none within 30 m)
##   roof    height of that building above the road, just behind the wall (0: no wall)
##   kind    0 no lamp, 1 post on the ground, 2 post on a bridge deck, 3 bracket on a building wall
##   x y z   where the lamp stands (kind 1, 2) or where the bracket meets the wall (kind 3)
## A row is [offset, in_tunnel, left, right], and a side is [edge, facade, roof, kind, x, y, z].
## Lamps stand 1.3 m outside the road edge. Nothing stands on a road, in a building, in a tunnel or in a stop zone.

const STEP := 20.0
const REACH := 17.0  # Widest half road we look for.
const LAMP_OUT := 1.3
const GROUND_LAYER := 2
const DECK_LAYER := 4
const ROAD_LAYER := 8
const WALL_LAYER := 1
const STOP_ZONE := 26.0  # Metres along the road on both sides of a stop. PEOPLE module owns that box.
const TUNNEL_MARGIN := 14.0

var space: PhysicsDirectSpaceState3D
var curve := Curve3D.new()


func _initialize() -> void:
	var route: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/route.json"))
	curve.bake_interval = 2.0
	for i in route["path"].size():
		var p: Array = route["path"][i]
		curve.add_point(Vector3(p[0], route["heights"][i] + 0.1, p[1]))
	var city: Node3D = load("res://assets/city.glb").instantiate()
	root.add_child(city)
	for body in city.find_children("*", "StaticBody3D", true, false):
		var label := String(body.get_parent().name) + String(body.name)
		if label.contains("span_deck"):
			body.collision_layer = DECK_LAYER
		elif label.contains("roads"):
			body.collision_layer = ROAD_LAYER
		elif label.contains("ground"):
			body.collision_layer = GROUND_LAYER
	for i in 4:
		await physics_frame
	space = root.get_world_3d().direct_space_state

	var length := curve.get_baked_length()
	var to_curve: float = length / route["length_m"]
	var stop_offsets := []
	for s in route["stops"]:
		stop_offsets.append(curve.get_closest_offset(Vector3(s["x"], s["y"], s["z"])))
	var rows := []
	var count := {0: 0, 1: 0, 2: 0, 3: 0}
	var why := {}
	var offset := STEP
	while offset < length - 10.0:
		var centre := curve.sample_baked(offset)
		var right := (curve.sample_baked(offset + 2.0) - curve.sample_baked(offset - 2.0)).normalized().cross(Vector3.UP).normalized()
		var tunnel := 0
		for t in route["tunnels"]:
			if offset > t[0] * to_curve - TUNNEL_MARGIN and offset < t[1] * to_curve + TUNNEL_MARGIN:
				tunnel = 1
		var row := [snappedf(offset, 0.01), tunnel]
		for side in [-1.0, 1.0]:
			var out: Vector3 = right * side
			var edge := _edge(centre, out)
			var facade := _wall(centre + Vector3.UP * 5.0, out, 30.0, true)
			var roof := 0.0
			if facade >= 0.0:
				var behind: Vector3 = centre + out * (facade + 0.7)
				var top := _ray(behind + Vector3.UP * 90.0, behind, WALL_LAYER)
				if not top.is_empty():
					roof = top["position"].y - centre.y
			var lamp := [0, 0.0, 0.0, 0.0]
			var reason := "ok"
			var in_stop := false
			if side > 0.0:
				for s in stop_offsets:
					if absf(offset - s) < STOP_ZONE:
						in_stop = true
			if tunnel == 1:
				reason = "tunnel"
			elif in_stop:
				reason = "stop"
			elif edge < 0.0:
				reason = "no edge"
			else:
				var found := _lamp(centre, out, edge)
				lamp = found[0]
				reason = found[1]
			count[lamp[0]] += 1
			why[reason] = why.get(reason, 0) + 1
			row.append([snappedf(edge, 0.01), snappedf(facade, 0.01), snappedf(roof, 0.1), lamp[0], snappedf(lamp[1], 0.01), snappedf(lamp[2], 0.01), snappedf(lamp[3], 0.01)])
		rows.append(row)
		offset += STEP
	var file := FileAccess.open("res://data/sky_roadside.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"step": STEP, "rows": rows}))
	file.close()
	print("REPORT rows %d, lamps: none %d, ground %d, deck %d, wall %d, reasons %s" % [rows.size(), count[0], count[1], count[2], count[3], why])
	quit()


func _ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))


## Height of the road under a point near the route, or NAN when there is no road at about the route height.
func _road_y(at: Vector3) -> float:
	var hit := _ray(at + Vector3.UP * 2.5, at - Vector3.UP * 3.0, ROAD_LAYER | DECK_LAYER)
	if hit.is_empty():
		return NAN
	return hit["position"].y


func _edge(centre: Vector3, out: Vector3) -> float:
	var last := -1.0
	var d := 0.0
	while d <= REACH:
		var y := _road_y(centre + out * d)
		if is_nan(y):
			if last >= 0.0 or d > 3.0:
				break
		else:
			last = d
		d += 0.25
	if last < 0.0 or last >= REACH - 0.01:
		return -1.0
	return last


## Distance to the first wall along a level ray. With `buildings_only`, bridge walls and barriers do not count.
func _wall(from: Vector3, out: Vector3, reach: float, buildings_only: bool) -> float:
	var hit := _ray(from, from + out * reach, WALL_LAYER)
	if hit.is_empty():
		return -1.0
	var body: Node = hit["collider"]
	var label := String(body.get_parent().name) + String(body.name)
	if buildings_only and not label.contains("buildings"):
		return -1.0
	return from.distance_to(hit["position"])


## Returns [[kind, x, y, z], reason].
func _lamp(centre: Vector3, out: Vector3, edge: float) -> Array:
	var none := [0, 0.0, 0.0, 0.0]
	# A building wall close to the road: the lamp hangs on the wall.
	var wall := _wall(centre + Vector3.UP * 1.5, out, edge + LAMP_OUT + 1.2, true)
	if wall >= 0.0:
		var high := _wall(centre + Vector3.UP * 6.0, out, wall + 1.5, true)
		if high >= 0.0 and absf(high - wall) < 0.8:
			var at := centre + out * high
			return [[3, at.x, centre.y, at.z], "wall"]
		return [none, "low wall"]
	var d := edge + LAMP_OUT
	var at := centre + out * d
	if not is_nan(_road_y(at)):
		d = edge + 0.6
		at = centre + out * d
		if not is_nan(_road_y(at)):
			return [none, "on road"]
	var ground := _ray(at + Vector3.UP * 3.0, at - Vector3.UP * 9.0, GROUND_LAYER | ROAD_LAYER | DECK_LAYER)
	if ground.is_empty() or centre.y - ground["position"].y > 1.6 or ground["position"].y - centre.y > 2.2:
		# A bridge or a high bank: the post stands on the edge of the deck.
		var on_deck := centre + out * (edge - 0.2)
		var y := _road_y(on_deck)
		if is_nan(y):
			return [none, "no deck"]
		return [[2, on_deck.x, y, on_deck.z], "deck"]
	# Under a roof or inside a building.
	var roof := _ray(at + Vector3.UP * 60.0, ground["position"] + Vector3.UP * 0.4, WALL_LAYER)
	if not roof.is_empty():
		var body: Node = roof["collider"]
		if (String(body.get_parent().name) + String(body.name)).contains("buildings"):
			return [none, "in building"]
	return [[1, at.x, ground["position"].y, at.z], "ground"]
