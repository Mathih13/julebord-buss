extends RefCounted
## Only the first and last 60 m of a tube are cut out in build_city.py.
## The slope back up to the hill can pass right through the inside. Give the
## render mesh coordinates relative to the tunnel floor. Leave physics alone.
const CELL := 48.0
const STEP := preload("res://ground/ground_bake.gd").PATH_STEP

static func prepare(city: Node, route: Dictionary) -> void:
	var grid := {}
	for tunnel in route["tunnels"]:
		for i in range(floori(tunnel[0] / STEP), mini(ceili(tunnel[1] / STEP), route.path.size() - 1)):
			var a := Vector2(route.path[i][0], route.path[i][1])
			var b := Vector2(route.path[i + 1][0], route.path[i + 1][1])
			var key := Vector2i((a / CELL).floor())
			# Include the corners of every 12 m terrain triangle touching the tube.
			for x in range(key.x - 1, key.x + 2):
				for z in range(key.y - 1, key.y + 2):
					var cell := Vector2i(x, z)
					if not grid.has(cell):
						grid[cell] = []
					grid[cell].append([a, b, route.heights[i], route.heights[i + 1], i * STEP, tunnel])

	for terrain in city.find_children("ground*", "MeshInstance3D", true, false):
		var bounds: AABB = terrain.get_aabb()
		var rect := Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
		if not grid.keys().any(func(cell): return rect.grow(CELL).has_point(Vector2(cell) * CELL)):
			continue
		var arrays: Array = terrain.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv := PackedVector2Array()
		var valid := PackedVector2Array()
		uv.resize(points.size())
		valid.resize(points.size())
		for j in points.size():
			var p := Vector2(points[j].x, points[j].z)
			var best := 32.0 * 32.0
			for seg in grid.get(Vector2i((p / CELL).floor()), []):
				var delta: Vector2 = seg[1] - seg[0]
				var t := clampf((p - seg[0]).dot(delta) / maxf(delta.length_squared(), 0.0001), 0.0, 1.0)
				var diff: Vector2 = p - (seg[0] + delta * t)
				if diff.length_squared() >= best:
					continue
				best = diff.length_squared()
				var along: float = seg[4] + t * STEP
				if along > seg[5][0] + 20.0 and along < seg[5][1] - 20.0:
					valid[j] = Vector2.RIGHT
					uv[j] = Vector2(delta.normalized().cross(diff), points[j].y - lerpf(seg[2], seg[3], t))
				else:
					valid[j] = Vector2.ZERO
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = valid
		var cut := ArrayMesh.new()
		cut.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		terrain.mesh = cut
