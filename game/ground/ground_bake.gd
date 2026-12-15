@tool
extends RefCounted
## GROUND module. Adds per-vertex data to the meshes of city.glb. The geometry and the collision stay as they are.
##
## city.glb has positions and vertex colours only. A facade needs more: where a wall starts and ends, how high
## it is and which building it belongs to. This script finds that from the triangles and writes it to UV, UV2,
## CUSTOM0 and CUSTOM1. It also gives terrain and roads smooth normals.
## It runs once, at import, from ground_import.gd. The shaders in this directory read the result.
##
## Buildings, per wall vertex:
##   COLOR.a  1 = wall, 0 = roof
##   UV       x = metres along the facade from its left end, y = metres above the ground line of the building
##   UV2      x = facade length, y = eave height of the facade above the ground line
##   CUSTOM0  x = metres below the wall top, y = position of the gable peak along the facade (-1: no gable),
##            z = peak height above the eave, w = building seed 0..1
##   CUSTOM1  x = 1 in the city centre, y = perimeter of the building, z = 1 for a wall shared with a neighbour
##            w = 16 * storeys + facade type (tools/facades.py), zero for distant buildings
## Buildings, per roof vertex:
##   UV       x = 0, y = metres above the eave
##   UV2      x = ridge height above the eave
##   CUSTOM0  w = roof seed 0..1
## Roads and decks:
##   UV       x = metres right of the route centre line (999 when the triangle is not on the route),
##            y = metres along the route
## Tunnel and bridge walls:
##   UV       x = metres along the wall, y = metres above the wall foot
##   UV2      x = metres below the wall top

const VERSION := 7
const ROOF := Color(0.90, 0.93, 0.97)  # tools/build_city.py
const WALLS := [Color(0.93, 0.91, 0.86), Color(0.90, 0.87, 0.80), Color(0.72, 0.36, 0.28), Color(0.80, 0.68, 0.48),
	Color(0.62, 0.66, 0.70), Color(0.56, 0.27, 0.22), Color(0.95, 0.94, 0.92)]
const GROUND_LINE := 1.0  # build_city.py starts walls this far under the lowest ground of a building.
const CHAIN_COS := 0.978  # Wall parts that turn less than 12 degrees are one facade.
const CENTRE_FROM := 4100.0  # Route metres of the city centre (Kvadraturen).
const CENTRE_TO := 5400.0
const CENTRE_REACH := 420.0  # Metres from that part of the route that count as city centre.
const PATH_STEP := 10.0  # Metres between route points in route.json.
const ROUTE_REACH := 16.0  # A road vertex further than this from the route gets no route coordinates.
const EDGE_REACH := 150.0  # Road edges within this distance of the route get a snowbank.
const BANK_PROFILE := [Vector2(-1.3, 0.035), Vector2(-0.15, 0.05), Vector2(0.4, 0.3), Vector2(1.25, -0.7)]  # Metres out from the road edge, metres above it.
const BANK_TOLERANCE := 0.15  # Metres the bank may leave the true road edge, to save triangles in round corners.
const BANK_PIECE := 10.0  # Longest piece of bank in metres. Longer pieces would leave the road surface.
const BANK_CHUNK := 250.0  # Metres per bank mesh, so far banks can be skipped.
const BANK_LOW := 0.2  # Height factor of the bank at a bus stop.
const STOP_CLEAR := 16.0  # Metres around a stop where the bank is low.
const SPAN_HALF := 13.5  # Reach of the snowbank exclusion at a span end.
const CUSTOM_FLAGS := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
	| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)


## True when the meshes of this city scene carry the data of this script.
static func is_baked(city: Node) -> bool:
	return city.get_meta("ground_bake", 0) == VERSION


static func bake_city(city: Node, route: Dictionary) -> void:
	var path := _route_path(route)
	var landmark := ShaderMaterial.new()
	landmark.shader = preload("res://ground/ground_landmark.gdshader")
	var grounds: Array[MeshInstance3D] = []
	var roads: Array[MeshInstance3D] = []
	for node in city.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node
		var label := String(mesh.name)
		if label.begins_with("buildings"):
			mesh.mesh = bake_buildings(mesh.mesh, path)
		elif label.begins_with("landmark"):
			mesh.material_override = landmark
			mesh.visibility_range_end = 1200.0
		elif label.begins_with("ground"):
			grounds.append(mesh)
		elif label.begins_with("roads") or label.begins_with("span_deck"):
			roads.append(mesh)
			if label.begins_with("roads"):
				mesh.visibility_range_end = 1050.0
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif label.begins_with("span_walls"):
			mesh.mesh = bake_span_walls(mesh.mesh)
	bake_edges(city, route)  # Before the roads get new meshes: it reads the same triangles.
	_bake_smooth(grounds, {})
	_bake_smooth(roads, path)
	city.set_meta("ground_bake", VERSION)


## Route points with the metres along the route, and a grid to find the segments near a point.
static func _route_path(route: Dictionary) -> Dictionary:
	var points := PackedVector2Array()
	var along := PackedFloat32Array()
	for i in route["path"].size():
		points.append(Vector2(route["path"][i][0], route["path"][i][1]))
		along.append(minf(i * PATH_STEP, route["length_m"]))  # build_city.py samples the route every PATH_STEP.
	var grid := {}
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var lo := Vector2i(floori((minf(a.x, b.x) - ROUTE_REACH) / 32.0), floori((minf(a.y, b.y) - ROUTE_REACH) / 32.0))
		var hi := Vector2i(floori((maxf(a.x, b.x) + ROUTE_REACH) / 32.0), floori((maxf(a.y, b.y) + ROUTE_REACH) / 32.0))
		for gx in range(lo.x, hi.x + 1):
			for gy in range(lo.y, hi.y + 1):
				var key := Vector2i(gx, gy)
				if not grid.has(key):
					grid[key] = PackedInt32Array()
				grid[key].append(i)
	var centre := PackedVector2Array()
	for i in points.size():
		if along[i] >= CENTRE_FROM and along[i] <= CENTRE_TO:
			centre.append(points[i])
	return {"points": points, "along": along, "grid": grid, "centre": centre, "heights": route["heights"]}


static func _colour_id(c: Color) -> int:
	for i in WALLS.size():
		var w: Color = WALLS[i]
		if absf(c.r - w.r) < 0.012 and absf(c.g - w.g) < 0.012 and absf(c.b - w.b) < 0.012:
			return i
	return -1


static func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _unindexed(mesh: ArrayMesh) -> Array:
	var arrays := mesh.surface_get_arrays(0)
	var index = arrays[Mesh.ARRAY_INDEX]
	if index == null:
		return [arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_COLOR]]
	var source_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var source_c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var v := PackedVector3Array()
	var c := PackedColorArray()
	v.resize(index.size())
	c.resize(index.size())
	for i in index.size():
		v[i] = source_v[index[i]]
		c[i] = source_c[index[i]]
	return [v, c]


static func bake_buildings(mesh: ArrayMesh, path: Dictionary) -> ArrayMesh:
	var source := _unindexed(mesh)
	var verts: PackedVector3Array = source[0]
	var colours: PackedColorArray = source[1]
	var count := verts.size()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var custom0 := PackedFloat32Array()
	var custom1 := PackedFloat32Array()
	normals.resize(count)
	tangents.resize(count * 4)
	uv.resize(count)
	uv2.resize(count)
	custom0.resize(count * 4)
	custom1.resize(count * 4)

	# Pass 1. Face normals. Wall triangles pair up into quads. Roof triangles join into roofs.
	var quad_of := {}  # Vector4(left x, left z, right x, right z) -> quad
	var q_a := PackedVector2Array()  # Left end, seen from outside.
	var q_b := PackedVector2Array()
	var q_base := PackedFloat32Array()
	var q_top_a := PackedFloat32Array()
	var q_top_b := PackedFloat32Array()
	var q_normal := PackedVector3Array()
	var q_colour := PackedInt32Array()
	var schedule := PackedInt32Array()
	schedule.resize(count / 3)
	var tri_quad := PackedInt32Array()
	tri_quad.resize(count / 3)
	var roof_at := {}  # Vector3 -> first roof triangle at this corner
	var roof_parent := PackedInt32Array()
	roof_parent.resize(count / 3)
	for t in count / 3:
		var a := verts[t * 3]
		var b := verts[t * 3 + 1]
		var c := verts[t * 3 + 2]
		var n := (c - a).cross(b - a).normalized()
		var paint := colours[t * 3]
		var encoded := roundi(paint.a * 255.0)
		schedule[t] = encoded if encoded < 255 else 0
		var is_roof := schedule[t] == 0 and _colour_id(paint) < 0
		tri_quad[t] = -1
		roof_parent[t] = t
		for k in 3:
			normals[t * 3 + k] = n
			var colour := colours[t * 3 + k]
			colour.a = 0.0 if is_roof else 1.0
			colours[t * 3 + k] = colour
		if is_roof:
			var slope := Vector3(n.x, 0.0, n.z)
			var down := slope.normalized() if slope.length() > 0.01 else Vector3.RIGHT
			var across := Vector3.UP.cross(down).normalized()
			for k in 3:
				var corner := verts[t * 3 + k]
				tangents[(t * 3 + k) * 4] = across.x
				tangents[(t * 3 + k) * 4 + 1] = across.y
				tangents[(t * 3 + k) * 4 + 2] = across.z
				tangents[(t * 3 + k) * 4 + 3] = 1.0
				if roof_at.has(corner):
					var root := _find(roof_parent, roof_at[corner])
					var mine := _find(roof_parent, t)
					if root != mine:
						roof_parent[mine] = root
				else:
					roof_at[corner] = t
			continue
		if absf(n.y) > 0.3:
			continue  # Not a roof by colour and not upright: leave it plain.
		n = Vector3(n.x, 0.0, n.z).normalized()
		var right := Vector3.UP.cross(n)  # To the right for somebody who looks at the wall from outside.
		var left_s := INF
		var right_s := -INF
		var left := Vector2.ZERO
		var right_end := Vector2.ZERO
		for k in 3:
			var corner := verts[t * 3 + k]
			var s := corner.dot(right)
			if s < left_s:
				left_s = s
				left = Vector2(corner.x, corner.z)
			if s > right_s:
				right_s = s
				right_end = Vector2(corner.x, corner.z)
		if right_s - left_s < 0.01:
			continue
		var key := Vector4(left.x, left.y, right_end.x, right_end.y)
		var q: int
		if quad_of.has(key):
			q = quad_of[key]
		else:
			q = q_a.size()
			quad_of[key] = q
			q_a.append(left)
			q_b.append(right_end)
			q_base.append(INF)
			q_top_a.append(-INF)
			q_top_b.append(-INF)
			q_normal.append(n)
			q_colour.append(_colour_id(paint) if schedule[t] == 0 else 8 + paint.to_rgba32() % 8388607)
		tri_quad[t] = q
		for k in 3:
			var corner := verts[t * 3 + k]
			q_base[q] = minf(q_base[q], corner.y)
			if Vector2(corner.x, corner.z) == left:
				q_top_a[q] = maxf(q_top_a[q], corner.y)
			else:
				q_top_b[q] = maxf(q_top_b[q], corner.y)
	var quads := q_a.size()

	# Pass 2. Quads that share a corner and a colour are one building.
	var parent := PackedInt32Array()
	parent.resize(quads)
	var corner_owner := {}  # Vector3(x, z, colour) -> quad
	for q in quads:
		parent[q] = q
	for q in quads:
		for end in [q_a[q], q_b[q]]:
			var key := Vector3(end.x, end.y, q_colour[q])
			if corner_owner.has(key):
				var root := _find(parent, corner_owner[key])
				var mine := _find(parent, q)
				if root != mine:
					parent[mine] = root
			else:
				corner_owner[key] = q
	var perimeter := {}  # root -> metres
	var q_shared := PackedByteArray()
	q_shared.resize(quads)
	for q in quads:
		var root := _find(parent, q)
		perimeter[root] = perimeter.get(root, 0.0) + q_a[q].distance_to(q_b[q])
		# The same wall the other way round belongs to the neighbour: a party wall.
		q_shared[q] = 1 if quad_of.has(Vector4(q_b[q].x, q_b[q].y, q_a[q].x, q_a[q].y)) else 0

	# Pass 3. Quads in a row are one facade.
	var starts := {}  # Vector3(left x, left z, building) -> quads that start there
	for q in quads:
		var key := Vector3(q_a[q].x, q_a[q].y, _find(parent, q))
		if not starts.has(key):
			starts[key] = PackedInt32Array()
		starts[key].append(q)
	var next := PackedInt32Array()
	var previous := PackedInt32Array()
	next.resize(quads)
	previous.resize(quads)
	next.fill(-1)
	previous.fill(-1)
	for q in quads:
		var key := Vector3(q_b[q].x, q_b[q].y, _find(parent, q))
		var best := -1
		var best_cos := CHAIN_COS
		for other in starts.get(key, PackedInt32Array()):
			var cosine := q_normal[q].dot(q_normal[other])
			if other != q and cosine > best_cos and previous[other] < 0 and q_shared[other] == q_shared[q]:
				best = other
				best_cos = cosine
		if best >= 0:
			next[q] = best
			previous[best] = q
	var q_u := PackedFloat32Array()  # Start of the quad along its facade.
	var q_length := PackedFloat32Array()  # Facade length.
	var q_eave := PackedFloat32Array()  # Lowest wall top of the facade, world height.
	var q_peak_u := PackedFloat32Array()
	var q_peak := PackedFloat32Array()  # Highest wall top of the facade, world height.
	var done := PackedByteArray()
	for list in [q_u, q_length, q_eave, q_peak_u, q_peak, done]:
		list.resize(quads)
	for round in 2:  # Round 0: facades with a left end. Round 1: closed rings, such as a silo.
		for first in quads:
			if done[first] == 1 or (round == 0 and previous[first] >= 0):
				continue
			var chain := PackedInt32Array()
			var q := first
			var length := 0.0
			var eave := INF
			var peak := -INF
			var peak_u := 0.0
			while q >= 0 and done[q] == 0:
				done[q] = 1
				chain.append(q)
				q_u[q] = length
				var span := q_a[q].distance_to(q_b[q])
				eave = minf(eave, minf(q_top_a[q], q_top_b[q]))
				if q_top_a[q] > peak:
					peak = q_top_a[q]
					peak_u = length
				if q_top_b[q] > peak:
					peak = q_top_b[q]
					peak_u = length + span
				length += span
				q = next[q]
			for member in chain:
				q_length[member] = length
				q_eave[member] = eave
				q_peak[member] = peak
				q_peak_u[member] = peak_u if peak - eave > 0.3 else -1.0

	# Pass 4. Roofs: eave and ridge height of each roof.
	var roof_low := {}
	var roof_high := {}
	for t in count / 3:
		if colours[t * 3].a > 0.5:
			continue
		var root := _find(roof_parent, t)
		for k in 3:
			var y := verts[t * 3 + k].y
			roof_low[root] = minf(roof_low.get(root, INF), y)
			roof_high[root] = maxf(roof_high.get(root, -INF), y)

	# Pass 5. Write the vertex data.
	var centre: PackedVector2Array = path.get("centre", PackedVector2Array())
	var in_centre := {}  # building -> 0 or 1
	for t in count / 3:
		var q := tri_quad[t]
		if q < 0:
			if colours[t * 3].a < 0.5:
				var root := _find(roof_parent, t)
				var first := verts[root * 3]
				var seed := fposmod(sin(first.x * 12.9898 + first.z * 78.233) * 43758.5453, 1.0)
				for k in 3:
					var i := t * 3 + k
					uv[i] = Vector2(0.0, verts[i].y - roof_low[root])
					uv2[i] = Vector2(roof_high[root] - roof_low[root], 0.0)
					custom0[i * 4 + 3] = seed
			continue
		var building := _find(parent, q)
		if not in_centre.has(building):
			var near := 0.0
			for p in centre:
				if p.distance_squared_to(q_a[building]) < CENTRE_REACH * CENTRE_REACH:
					near = 1.0
					break
			in_centre[building] = near
		var ground := q_base[q] + GROUND_LINE
		var home := q_a[building]
		var seed := fposmod(sin(home.x * 12.9898 + home.y * 78.233) * 43758.5453, 1.0)
		var n := q_normal[q]
		var right := Vector3.UP.cross(n)
		var span := q_a[q].distance_to(q_b[q])
		for k in 3:
			var i := t * 3 + k
			var corner := verts[i]
			var s := clampf(Vector2(corner.x, corner.z).distance_to(q_a[q]) / span, 0.0, 1.0)
			var top := lerpf(q_top_a[q], q_top_b[q], s)
			normals[i] = n
			tangents[i * 4] = right.x
			tangents[i * 4 + 1] = right.y
			tangents[i * 4 + 2] = right.z
			tangents[i * 4 + 3] = 1.0
			uv[i] = Vector2(q_u[q] + s * span, corner.y - ground)
			uv2[i] = Vector2(q_length[q], q_eave[q] - ground)
			custom0[i * 4] = top - corner.y
			custom0[i * 4 + 1] = q_peak_u[q]
			custom0[i * 4 + 2] = q_peak[q] - q_eave[q]
			custom0[i * 4 + 3] = seed
			custom1[i * 4] = in_centre[building]
			custom1[i * 4 + 1] = perimeter[building]
			custom1[i * 4 + 2] = q_shared[q]
			custom1[i * 4 + 3] = schedule[t]

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_CUSTOM0] = custom0
	arrays[Mesh.ARRAY_CUSTOM1] = custom1
	return _rebuilt(mesh, arrays, {}, CUSTOM_FLAGS)


## Tunnel tubes, bridge rails and pillars. Each upright quad gets its own coordinates.
static func bake_span_walls(mesh: ArrayMesh) -> ArrayMesh:
	var source := _unindexed(mesh)
	var verts: PackedVector3Array = source[0]
	var colours: PackedColorArray = source[1]
	var count := verts.size()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	normals.resize(count)
	uv.resize(count)
	uv2.resize(count)
	var top_of := {}  # Vector4(x, z, normal x, normal z) -> highest point of the wall at this corner
	var base_of := {}
	for t in count / 3:
		var a := verts[t * 3]
		var n := (verts[t * 3 + 2] - a).cross(verts[t * 3 + 1] - a).normalized()
		for k in 3:
			normals[t * 3 + k] = n
			if absf(n.y) < 0.3:
				var corner := verts[t * 3 + k]
				var key := Vector4(corner.x, corner.z, snappedf(n.x, 0.05), snappedf(n.z, 0.05))
				top_of[key] = maxf(top_of.get(key, -INF), corner.y)
				base_of[key] = minf(base_of.get(key, INF), corner.y)
	for t in count / 3:
		var n := normals[t * 3]
		if absf(n.y) >= 0.3:
			for k in 3:
				var corner := verts[t * 3 + k]
				uv[t * 3 + k] = Vector2(corner.x, corner.z)
				uv2[t * 3 + k] = Vector2(99.0, 0.0)
			continue
		var right := Vector3.UP.cross(Vector3(n.x, 0.0, n.z).normalized())
		for k in 3:
			var corner := verts[t * 3 + k]
			var key := Vector4(corner.x, corner.z, snappedf(n.x, 0.05), snappedf(n.z, 0.05))
			uv[t * 3 + k] = Vector2(corner.dot(right), corner.y - base_of[key])
			uv2[t * 3 + k] = Vector2(top_of[key] - corner.y, 0.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	return _rebuilt(mesh, arrays, {}, 0)


## Smooth normals for terrain and roads: the mean of the face normals around each point, over all chunks.
## With a route path, road vertices also get their place across and along the route.
static func _bake_smooth(meshes: Array[MeshInstance3D], path: Dictionary) -> void:
	var sums := {}  # Vector3 -> summed face normal
	var all := []
	for node in meshes:
		var mesh: ArrayMesh = node.mesh
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in index.size() / 3:
			var a := verts[index[t * 3]]
			var b := verts[index[t * 3 + 1]]
			var c := verts[index[t * 3 + 2]]
			var n := (c - a).cross(b - a)  # Not normalised: large triangles count more.
			sums[a] = sums.get(a, Vector3.ZERO) + n
			sums[b] = sums.get(b, Vector3.ZERO) + n
			sums[c] = sums.get(c, Vector3.ZERO) + n
		all.append([node, arrays])
	for entry in all:
		var node: MeshInstance3D = entry[0]
		var arrays: Array = entry[1]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals := PackedVector3Array()
		normals.resize(verts.size())
		for i in verts.size():
			var n: Vector3 = sums[verts[i]]
			normals[i] = n.normalized() if n.length_squared() > 0.0 else Vector3.UP
		arrays[Mesh.ARRAY_NORMAL] = normals
		if not path.is_empty():
			arrays[Mesh.ARRAY_TEX_UV] = _route_coordinates(verts, arrays[Mesh.ARRAY_INDEX], path)
		node.mesh = _rebuilt(node.mesh, arrays, _lods(node.mesh, verts.size()), 0)


## Per vertex: x = metres right of the route, y = metres along it. Triangles off the route get x = 999.
static func _route_coordinates(verts: PackedVector3Array, index: PackedInt32Array, path: Dictionary) -> PackedVector2Array:
	var points: PackedVector2Array = path["points"]
	var along: PackedFloat32Array = path["along"]
	var grid: Dictionary = path["grid"]
	var uv := PackedVector2Array()
	uv.resize(verts.size())
	for i in verts.size():
		var p := Vector2(verts[i].x, verts[i].z)
		var best := ROUTE_REACH * ROUTE_REACH
		uv[i] = Vector2(999.0, 0.0)
		for segment in grid.get(Vector2i(floori(p.x / 32.0), floori(p.y / 32.0)), PackedInt32Array()):
			var a := points[segment]
			var b := points[segment + 1]
			var ab := b - a
			var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var d := p.distance_squared_to(a + ab * t)
			if d < best:
				var heights: Array = path["heights"]
				if absf(verts[i].y - lerpf(heights[segment], heights[segment + 1], t)) > 2.5:
					continue  # Crossing road on another level.
				best = d
				# World z is south, so "right of travel" is the direction rotated clockwise seen from above.
				var side := signf(ab.x * (p.y - a.y) - ab.y * (p.x - a.x))
				uv[i] = Vector2(side * sqrt(d), lerpf(along[segment], along[segment + 1], t))
	# A triangle whose corners sit on different parts of the route has no meaning across it.
	var invalid := PackedInt32Array()
	for t in index.size() / 3:
		var a := uv[index[t * 3]]
		var b := uv[index[t * 3 + 1]]
		var c := uv[index[t * 3 + 2]]
		var reach := maxf(absf(a.y - b.y), maxf(absf(b.y - c.y), absf(a.y - c.y)))
		if a.x > 900.0 or b.x > 900.0 or c.x > 900.0 or reach > 40.0:
			for k in 3:
				invalid.append(index[t * 3 + k])
	# Shared vertices must not propagate rejection into the next triangle.
	for i in invalid:
		uv[i] = Vector2(999.0, uv[i].y)
	return uv


static func _lods(mesh: ArrayMesh, vertex_count: int) -> Dictionary:
	var lods := {}
	var surface := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	for lod in surface.get("lods", []):
		var bytes: PackedByteArray = lod["index_data"]
		var index := PackedInt32Array()
		if vertex_count <= 65536:
			index.resize(bytes.size() / 2)
			for i in index.size():
				index[i] = bytes.decode_u16(i * 2)
		else:
			index = bytes.to_int32_array()
		lods[lod["edge_length"]] = index
	return lods


static func _rebuilt(old: ArrayMesh, arrays: Array, lods: Dictionary, flags: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, flags)
	mesh.shadow_mesh = old.shadow_mesh
	mesh.resource_name = old.resource_name
	return mesh


## Snowbanks. The road mesh is a sheet that ends in mid air, half a metre above the terrain. This finds the outer
## edges of all roads near the route and builds a strip along them: ploughed snow that lies a little way onto
## the asphalt, rises to a bank and drops to the terrain. New nodes "edges_x_z", without collision.
## Strip UV: x = metres out from the road edge (negative is on the road), y = height factor of the bank.
static func bake_edges(city: Node, route: Dictionary) -> void:
	var path := _route_path(route)
	var points: PackedVector2Array = path["points"]
	var near := {}  # Cells of 64 m within reach of the route.
	var cells := ceili(EDGE_REACH / 64.0)
	for p in points:
		for gx in range(-cells, cells + 1):
			for gy in range(-cells, cells + 1):
				near[Vector2i(floori(p.x / 64.0) + gx, floori(p.y / 64.0) + gy)] = true
	var spans: Array = []  # Route metres of every tunnel and bridge: the road is cut there.
	for node in city.find_children("span_deck*", "MeshInstance3D", true, false):
		spans.append_array(_span_ranges(node.mesh, path))
	var stops := PackedVector2Array()
	for stop in route["stops"]:
		stops.append(Vector2(stop["x"], stop["z"]))

	# Edges that belong to one triangle only are the outline of the road.
	var ids := {}  # Vector3 -> id
	var at := PackedVector3Array()
	var edges := {}  # lo id * 2^21 + hi id -> Vector3i(a, b, third corner), or false when two triangles share it
	for node in city.find_children("roads*", "MeshInstance3D", true, false):
		var arrays: Array = node.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var id_of := PackedInt32Array()
		id_of.resize(verts.size())
		for i in verts.size():
			var v := verts[i]
			if not ids.has(v):
				ids[v] = at.size()
				at.append(v)
			id_of[i] = ids[v]
		for t in index.size() / 3:
			for k in 3:
				var a := id_of[index[t * 3 + k]]
				var b := id_of[index[t * 3 + (k + 1) % 3]]
				var key := mini(a, b) * 2097152 + maxi(a, b)
				if edges.has(key):
					edges[key] = false
				else:
					edges[key] = Vector3i(a, b, id_of[index[t * 3 + (k + 2) % 3]])
	var outline: Array[Vector3i] = []
	var out_of: Array[Vector2] = []  # Unit vector away from the road, per outline edge.
	var slope_of: Array[Vector2] = []  # Height change of the road per metre east and south.
	var leaves := {}  # id -> the outline edge that starts here, or -2 when there is more than one
	var enters := {}  # id -> number of outline edges that end here
	for key in edges:
		if edges[key] is bool:
			continue
		var edge: Vector3i = edges[key]
		var a := at[edge.x]
		var b := at[edge.y]
		var c := at[edge.z]
		var middle := Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
		if not near.has(Vector2i(floori(middle.x / 64.0), floori(middle.y / 64.0))):
			continue
		if _on_span_cut((a + b) * 0.5, path, spans):
			continue
		var along := Vector2(b.x - a.x, b.z - a.z)
		var out := Vector2(-along.y, along.x).normalized()
		if out.dot(Vector2(c.x - a.x, c.z - a.z)) > 0.0:
			out = -out
		var n := (b - a).cross(c - a)
		if absf(n.y) < 0.0001 or along.length() < 0.0001:
			continue
		leaves[edge.x] = -2 if leaves.has(edge.x) else outline.size()
		enters[edge.y] = enters.get(edge.y, 0) + 1
		outline.append(edge)
		out_of.append(out)
		slope_of.append(Vector2(-n.x / n.y, -n.z / n.y))

	# Walk along the outline. Triangles all face up, so every edge runs the same way round the road.
	# The outline has thousands of tiny edges in every round corner: keep a point only where the line bends.
	var used := PackedByteArray()
	used.resize(outline.size())
	var chunks := {}  # Vector2i -> [vertices, normals, uvs]
	for round in 2:  # Round 0: lines with a start. Round 1: closed rings.
		for first in outline.size():
			if used[first] == 1:
				continue
			if round == 0 and enters.get(outline[first].x, 0) == 1 and leaves.get(outline[first].x, -2) >= 0:
				continue  # Not a start: something leads here.
			var line := PackedInt32Array()  # Outline edges in order.
			var e := first
			while e >= 0 and used[e] == 0:
				used[e] = 1
				line.append(e)
				var end := outline[e].y
				e = leaves.get(end, -1) if enters.get(end, 0) == 1 else -1
			var closed := e == first and line.size() > 2
			# Greedy: stretch each piece as far as it stays within BANK_TOLERANCE of the real outline.
			var kept := PackedInt32Array([0])  # Positions in `line` where a piece starts.
			var i := 0
			while i < line.size():
				var start := at[outline[line[i]].x]
				var j := i
				while j + 1 < line.size():
					var reach := at[outline[line[j + 1]].y]
					var run := Vector2(reach.x - start.x, reach.z - start.z)
					if run.length() > BANK_PIECE:
						break
					var fits := true
					for k in range(i, j + 1):
						var between := at[outline[line[k]].y]
						var t := clampf(Vector2(between.x - start.x, between.z - start.z).dot(run) / maxf(run.length_squared(), 0.0001), 0.0, 1.0)
						var on_piece := start.lerp(reach, t)
						if Vector2(between.x - on_piece.x, between.z - on_piece.z).length() > BANK_TOLERANCE or absf(between.y - on_piece.y) > 0.03:
							fits = false
							break
					if not fits:
						break
					j += 1
				i = j + 1
				kept.append(i)
			# Corner data per kept point: position, the road slope there, and how far it is from a stop.
			var pieces := kept.size() - 1
			var corner_at: Array[Vector3] = []
			var piece_out: Array[Vector2] = []
			for k in pieces:
				var from := at[outline[line[kept[k]]].x]
				var to := at[outline[line[kept[k + 1] - 1]].y]
				var run := Vector2(to.x - from.x, to.z - from.z)
				var out := Vector2(-run.y, run.x).normalized()
				if out.dot(out_of[line[kept[k]]]) < 0.0:
					out = -out
				corner_at.append(from)
				piece_out.append(out)
			corner_at.append(at[outline[line[line.size() - 1]].y])
			var rows := []
			for k in pieces + 1:
				var before := k - 1 if k > 0 else (pieces - 1 if closed else 0)
				var after := k if k < pieces else (0 if closed else pieces - 1)
				var mitre := piece_out[before] + piece_out[after]
				mitre = mitre.normalized() if mitre.length() > 0.2 else piece_out[after]
				mitre /= maxf(mitre.dot(piece_out[after]), 0.5)
				var slope := slope_of[line[mini(kept[mini(k, pieces - 1)], line.size() - 1)]]
				var p := corner_at[k]
				var flat := Vector2(p.x, p.z)
				var clear := INF
				for stop in stops:
					clear = minf(clear, stop.distance_to(flat))
				var height := lerpf(BANK_LOW, 1.0, smoothstep(STOP_CLEAR, STOP_CLEAR + 10.0, clear))
				height *= 1.0 + 0.3 * sin(p.x * 0.13 + p.z * 0.17) + 0.2 * sin(p.x * 0.37 - p.z * 0.29)
				var row := []
				for step_i in BANK_PROFILE.size():
					var step: Vector2 = BANK_PROFILE[step_i]
					var shift := mitre * step.x
					var y := p.y + step.y * (height if step.y > 0.06 else 1.0)
					if step.x < 0.0:
						y += slope.dot(shift)  # On the road: follow the road surface.
					# Normal of the profile here: square to the line between the profile points either side.
					var lower: Vector2 = BANK_PROFILE[maxi(step_i - 1, 0)]
					var upper: Vector2 = BANK_PROFILE[mini(step_i + 1, BANK_PROFILE.size() - 1)]
					var lean := Vector2(-(upper.y - lower.y) * height, upper.x - lower.x).normalized()
					var normal := Vector3(mitre.normalized().x * lean.x, lean.y, mitre.normalized().y * lean.x).normalized()
					row.append([Vector3(p.x + shift.x, y, p.z + shift.y), normal, Vector2(step.x, height)])
				rows.append(row)
			for k in pieces:
				var from := corner_at[k]
				var key := Vector2i(floori(from.x / BANK_CHUNK), floori(from.z / BANK_CHUNK))
				if not chunks.has(key):
					chunks[key] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
				var target: Array = chunks[key]
				for step_i in BANK_PROFILE.size() - 1:
					var quad := [rows[k][step_i], rows[k + 1][step_i], rows[k + 1][step_i + 1], rows[k][step_i], rows[k + 1][step_i + 1], rows[k][step_i + 1]]
					# Godot draws the side where the corners run clockwise. Make that the upper side.
					var facing: Vector3 = (quad[2][0] - quad[0][0]).cross(quad[1][0] - quad[0][0])
					if facing.y < 0.0:
						quad = [quad[0], quad[2], quad[1], quad[3], quad[5], quad[4]]
					for corner in quad:
						target[0].append(corner[0])
						target[1].append(corner[1])
						target[2].append(corner[2])
	for key in chunks:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = chunks[key][0]
		arrays[Mesh.ARRAY_NORMAL] = chunks[key][1]
		arrays[Mesh.ARRAY_TEX_UV] = chunks[key][2]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := MeshInstance3D.new()
		node.name = ("edges_%d_%d" % [key.x, key.y]).replace("-", "m")
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		city.add_child(node)
		node.owner = city


## Route metres [from, to] of each bridge and tunnel, read from the deck mesh: UV-less, so from the positions.
static func _span_ranges(deck: ArrayMesh, path: Dictionary) -> Array:
	var verts: PackedVector3Array = deck.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var index := PackedInt32Array()
	index.resize(verts.size())
	for i in verts.size():
		index[i] = i
	var uv := _route_coordinates(verts, index, path)
	var marks := PackedFloat32Array()
	for coordinate in uv:
		if coordinate.x < 900.0:
			marks.append(coordinate.y)
	marks.sort()
	var spans := []
	for mark in marks:
		if spans.is_empty() or mark - spans[-1][1] > 12.0:
			spans.append([mark, mark])
		else:
			spans[-1][1] = mark
	return spans


## True for an edge where build_city.py cut the road for a bridge or a tunnel. That is not the side of a road.
static func _on_span_cut(point: Vector3, path: Dictionary, spans: Array) -> bool:
	var uv := _route_coordinates(PackedVector3Array([point]), PackedInt32Array(), path)[0]
	if uv.x > 900.0 or absf(uv.x) > SPAN_HALF + 0.6:
		return false
	for span in spans:
		if uv.y > span[0] - 1.5 and uv.y < span[1] + 1.5:
			return true
	return false
