extends RefCounted
## Procedural meshes for the NATURE module: trees at three levels of detail, light strings and a star.
##
## Every tree is 1 unit tall and 1 unit wide, with the root at the origin. The MultiMesh instance
## scales it to metres (height on Y, crown width on X and Z).
## Vertex colour: RGB is the linear albedo. Alpha is the snow amount (1 = snow, 0 = bark or needles).
## Everything comes from fixed seeds, so every run builds the same meshes.

const SNOW := Color(0.80, 0.86, 0.97, 1.0)
const SNOW_SHADE := Color(0.50, 0.59, 0.80, 0.7)
const NEEDLE := Color(0.030, 0.075, 0.045, 0.0)
const NEEDLE_TIP := Color(0.045, 0.115, 0.060, 0.0)
const NEEDLE_DARK := Color(0.012, 0.030, 0.022, 0.0)
const PINE_NEEDLE := Color(0.040, 0.085, 0.050, 0.0)
const PINE_DARK := Color(0.016, 0.036, 0.026, 0.0)
const BARK := Color(0.060, 0.042, 0.032, 0.0)
const BARK_PINE := Color(0.230, 0.105, 0.045, 0.0)
const BARK_BIRCH := Color(0.62, 0.62, 0.60, 0.0)
const BARK_TWIG := Color(0.070, 0.050, 0.048, 0.0)
const FROST := Color(0.66, 0.69, 0.76, 0.6)


## Collects vertices and triangles. Winding and normals are fixed in `commit`, from the outward hints.
class Build:
	var points := PackedVector3Array()
	var hints := PackedVector3Array()
	var colours := PackedColorArray()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	var smooth_from := 0  # Vertices before this keep their hint as the final normal.

	func add(point: Vector3, hint: Vector3, colour: Color, uv := Vector2.ZERO) -> int:
		points.append(point)
		hints.append(hint)
		colours.append(colour)
		uvs.append(uv)
		return points.size() - 1

	func tri(a: int, b: int, c: int) -> void:
		index.append(a)
		index.append(b)
		index.append(c)

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, c)
		tri(a, c, d)

	## A closed ring of vertices around `centre`. `radii` and `heights` hold one value per point.
	func ring(centre: Vector3, radii: PackedFloat32Array, heights: PackedFloat32Array, phase: float,
			colour: Color, lift := 0.4) -> int:
		var first := points.size()
		var count := radii.size()
		for j in count:
			var angle := phase + TAU * j / count
			var out := Vector3(cos(angle), 0.0, sin(angle))
			add(centre + out * radii[j] + Vector3.UP * heights[j], (out + Vector3.UP * lift).normalized(), colour)
		return first

	func band(low: int, high: int, count: int) -> void:
		for j in count:
			var k := (j + 1) % count
			quad(low + j, low + k, high + k, high + j)

	func fan(apex: int, first: int, count: int) -> void:
		for j in count:
			tri(apex, first + j, first + (j + 1) % count)

	## A tapering tube along `path`. Returns nothing. The ends stay open.
	func tube(path: PackedVector3Array, radii: PackedFloat32Array, sides: int, colours_along: Array) -> void:
		var previous := -1
		for i in path.size():
			var along: Vector3
			if i == 0:
				along = path[1] - path[0]
			elif i == path.size() - 1:
				along = path[i] - path[i - 1]
			else:
				along = path[i + 1] - path[i - 1]
			along = along.normalized()
			var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.FORWARD).normalized()
			var up := side.cross(along)
			var first := points.size()
			for j in sides:
				var angle := TAU * j / sides
				var out := side * cos(angle) + up * sin(angle)
				add(path[i] + out * radii[i], out, colours_along[i])
			if previous >= 0:
				band(previous, first, sides)
			previous = first

	func commit(extra := 0.0) -> ArrayMesh:
		# Front faces are clockwise in Godot: the right-hand normal of a front face points inward.
		var normals := PackedVector3Array()
		normals.resize(points.size())
		for t in range(0, index.size(), 3):
			var a := index[t]
			var b := index[t + 1]
			var c := index[t + 2]
			var face := (points[b] - points[a]).cross(points[c] - points[a])
			if face.dot(hints[a] + hints[b] + hints[c]) > 0.0:
				index[t + 1] = c
				index[t + 2] = b
				face = -face
			normals[a] -= face
			normals[b] -= face
			normals[c] -= face
		for i in points.size():
			if i < smooth_from or normals[i].length_squared() < 1e-12:
				normals[i] = hints[i].normalized()
			else:
				normals[i] = normals[i].normalized()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = index
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if extra > 0.0:
			mesh.custom_aabb = mesh.get_aabb().grow(extra)
		return mesh

	func triangles() -> int:
		return index.size() / 3


static func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


static func _fill(count: int, value: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	out.fill(value)
	return out


## Half width of the spruce envelope at height `y` (0 to 1).
static func spruce_profile(y: float) -> float:
	var u := clampf((y - 0.05) / 0.95, 0.0, 1.0)
	return 0.5 * pow(1.0 - u, 0.82)


## A snow-laden spruce. `lobes` holds the number of branch tips of every tier, from the bottom up.
## `detail` 0 is the close mesh, 1 the middle mesh, 2 the far mesh.
static func spruce(seed_value: int, lobes: Array, detail: int) -> ArrayMesh:
	var rng := _rng(seed_value)
	var b := Build.new()
	if detail == 2:
		_spruce_far(b)
		return b.commit()
	var tiers := lobes.size()
	var lean := Vector3(rng.randf_range(-0.012, 0.012), 0.0, rng.randf_range(-0.012, 0.012))
	# Trunk. Only the foot shows below the lowest branches.
	var trunk_sides := 5 if detail == 0 else 3
	b.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.3, 0) + lean * 0.3]), PackedFloat32Array([0.034, 0.02]),
		trunk_sides, [BARK, BARK])
	var base := 0.055
	var top := 0.86
	var spacing := (top - base) / tiers
	for k in tiers:
		var low := base + spacing * k
		var high := minf(low + spacing * (1.9 if detail == 0 else 2.1), 0.97)
		var radius := spruce_profile(low) * rng.randf_range(0.93, 1.05)
		var centre := lean * low + Vector3(rng.randf_range(-0.01, 0.01), 0.0, rng.randf_range(-0.01, 0.01))
		_spruce_tier(b, rng, centre, low, high, radius, lobes[k], rng.randf() * TAU, detail)
	# The tip: a small snow cone.
	var tip_sides := 5 if detail == 0 else 3
	var tip_low := b.ring(lean * 0.87, _fill(tip_sides, 0.045), _fill(tip_sides, 0.87), rng.randf() * TAU, SNOW, 1.2)
	var tip := b.add(Vector3(0, 1.0, 0) + lean, Vector3.UP, SNOW)
	b.fan(tip, tip_low, tip_sides)
	return b.commit()


static func _spruce_tier(b: Build, rng: RandomNumberGenerator, centre: Vector3, low: float, high: float,
		radius: float, lobes: int, phase: float, detail: int) -> void:
	var count := lobes * 2
	var depth := high - low
	var rim_r := PackedFloat32Array()
	var rim_y := PackedFloat32Array()
	for j in count:
		if j % 2 == 0:  # A branch tip.
			rim_r.append(radius * rng.randf_range(0.9, 1.08))
			rim_y.append(low + depth * rng.randf_range(-0.03, 0.05))
		else:  # The gap between two branches.
			rim_r.append(radius * rng.randf_range(0.6, 0.7))
			rim_y.append(low + depth * rng.randf_range(0.2, 0.3))
	var inner := radius * 0.1 + 0.012
	# Where the snow ends, as a share of the way from the trunk to the rim. Snow fills the gaps further.
	var snow_r := PackedFloat32Array()
	var snow_y := PackedFloat32Array()
	var lip_r := PackedFloat32Array()
	var lip_y := PackedFloat32Array()
	var thick := radius * 0.05 + 0.004
	for j in count:
		var share := rng.randf_range(0.7, 0.82) if j % 2 == 0 else rng.randf_range(0.86, 0.95)
		var r := lerpf(inner, rim_r[j], share)
		var y := high - (high - rim_y[j]) * pow(share, 1.55)  # Umbrella curve: flat near the trunk, steep at the tip.
		lip_r.append(r)
		lip_y.append(y)
		snow_r.append(r + thick * 0.5)
		snow_y.append(y + thick)
	if detail == 0:
		var apex := b.ring(centre, _fill(count, inner), _fill(count, high + thick), phase, SNOW, 1.6)
		var mid_r := PackedFloat32Array()
		var mid_y := PackedFloat32Array()
		for j in count:
			mid_r.append(lerpf(inner, snow_r[j], 0.55))
			mid_y.append(lerpf(high + thick, snow_y[j], 0.3) + thick * 0.4)
		var mid := b.ring(centre, mid_r, mid_y, phase, SNOW, 1.4)
		var snow_edge := b.ring(centre, snow_r, snow_y, phase, SNOW, 0.9)
		var snow_under := b.ring(centre, snow_r, lip_y, phase, SNOW_SHADE, -0.2)
		var lip := b.ring(centre, snow_r, lip_y, phase, NEEDLE, 0.7)
		var rim := b.ring(centre, rim_r, rim_y, phase, NEEDLE_TIP, 0.1)
		var rim_under := b.ring(centre, rim_r, rim_y, phase, NEEDLE_DARK, -1.0)
		var under := b.ring(centre, _fill(count, inner + 0.01), _fill(count, low + depth * 0.4), phase, NEEDLE_DARK, -1.5)
		b.band(mid, apex, count)
		b.band(snow_edge, mid, count)
		b.band(snow_under, snow_edge, count)
		b.band(rim, lip, count)
		b.band(under, rim_under, count)
	else:
		var apex := b.add(centre + Vector3.UP * (high + thick), Vector3.UP, SNOW)
		var snow_edge := b.ring(centre, snow_r, snow_y, phase, SNOW, 0.9)
		var lip := b.ring(centre, snow_r, snow_y, phase, NEEDLE, 0.7)
		var rim := b.ring(centre, rim_r, rim_y, phase, NEEDLE_TIP, 0.1)
		var under := b.add(centre + Vector3.UP * (low + depth * 0.45), Vector3.DOWN, NEEDLE_DARK)
		b.fan(apex, snow_edge, count)
		b.band(rim, lip, count)
		b.fan(under, rim, count)


static func _spruce_far(b: Build) -> void:
	# The shader draws the tiers as bands of snow and needles (UV.x = 2, UV.y = height).
	var sides := 4
	var low := b.ring(Vector3.ZERO, _fill(sides, 0.45), _fill(sides, 0.04), 0.4, NEEDLE, 0.5)
	var mid := b.ring(Vector3.ZERO, _fill(sides, 0.29), _fill(sides, 0.4), 0.4, NEEDLE, 0.5)
	var apex := b.add(Vector3(0, 0.98, 0), Vector3.UP, NEEDLE)
	b.band(low, mid, sides)
	b.fan(apex, mid, sides)
	for i in b.points.size():
		b.uvs[i] = Vector2(2.0, b.points[i].y)


## A rounded mass of needles with a snow cap, the building block of a pine crown.
static func _pad(b: Build, rng: RandomNumberGenerator, centre: Vector3, wide: float, tall: float, sides: int,
		detail: int) -> void:
	var phase := rng.randf() * TAU
	var edge_r := PackedFloat32Array()
	var edge_y := PackedFloat32Array()
	var cap_r := PackedFloat32Array()
	var cap_y := PackedFloat32Array()
	var low_r := PackedFloat32Array()
	var low_y := PackedFloat32Array()
	for j in sides:
		edge_r.append(wide * rng.randf_range(0.86, 1.1))
		edge_y.append(tall * rng.randf_range(-0.12, 0.16))
		cap_r.append(edge_r[j] * 0.62)
		cap_y.append(tall * rng.randf_range(0.66, 0.8))
		low_r.append(edge_r[j] * 0.7)
		low_y.append(edge_y[j] - tall * 0.55)
	var top := b.add(centre + Vector3.UP * tall, Vector3.UP, SNOW)
	var bottom := b.add(centre - Vector3.UP * tall * 0.85, Vector3.DOWN, PINE_DARK)
	var cap := b.ring(centre, cap_r, cap_y, phase, SNOW, 1.5)
	var snow_edge := b.ring(centre, edge_r, edge_y, phase, SNOW, 0.4)
	var edge := b.ring(centre, edge_r, edge_y, phase, PINE_NEEDLE, -0.2)
	b.fan(top, cap, sides)
	b.band(snow_edge, cap, sides)
	if detail == 0:
		var low := b.ring(centre, low_r, low_y, phase, PINE_DARK, -1.0)
		b.band(low, edge, sides)
		b.fan(bottom, low, sides)
	else:
		b.fan(bottom, edge, sides)


## A pine: a tall bare trunk, orange near the top, and a crown of snow-capped masses.
static func pine(seed_value: int, detail: int) -> ArrayMesh:
	var rng := _rng(seed_value)
	var b := Build.new()
	var lean := Vector3(rng.randf_range(-0.05, 0.05), 0.0, rng.randf_range(-0.05, 0.05))
	var bend := Vector3(rng.randf_range(-0.03, 0.03), 0.0, rng.randf_range(-0.03, 0.03))
	var segments: int = [5, 2, 1][detail]
	var sides: int = [6, 3, 3][detail]
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var shades := []
	for i in segments + 1:
		var t := float(i) / segments
		path.append(Vector3(0, t * 0.84, 0) + lean * t + bend * sin(t * PI))
		radii.append(lerpf(0.042, 0.016, t))
		shades.append(BARK.lerp(BARK_PINE, smoothstep(0.25, 0.6, t)))
	b.tube(path, radii, sides, shades)
	var crown := Vector3(0, 0.83, 0) + lean
	if detail == 2:
		var top := b.add(crown + Vector3.UP * 0.16, Vector3.UP, SNOW)
		var snow_edge := b.ring(crown - Vector3.UP * 0.02, _fill(4, 0.42), _fill(4, 0.0), 0.3, SNOW.lerp(PINE_NEEDLE, 0.25), 0.4)
		var edge := b.ring(crown - Vector3.UP * 0.02, _fill(4, 0.42), _fill(4, 0.0), 0.3, PINE_NEEDLE, -0.3)
		var bottom := b.add(crown - Vector3.UP * 0.28, Vector3.DOWN, PINE_DARK)
		b.fan(top, snow_edge, 4)
		b.fan(bottom, edge, 4)
		return b.commit()
	var pad_sides := 7 if detail == 0 else 5
	_pad(b, rng, crown, 0.34, 0.165, pad_sides + (1 if detail == 0 else 0), detail)
	var pads := 4 if detail == 0 else 2
	var angle := rng.randf() * TAU
	for i in pads:
		angle += TAU / pads + rng.randf_range(-0.4, 0.4)
		var t := lerpf(0.86, 0.6, float(i + 1) / pads) + rng.randf_range(-0.03, 0.03)
		var from := Vector3(0, t * 0.84, 0) + lean * t + bend * sin(t * PI)
		var reach := rng.randf_range(0.17, 0.25)
		var wide := rng.randf_range(0.2, 0.25)
		var at := from + Vector3(cos(angle), 0.0, sin(angle)) * reach + Vector3.UP * rng.randf_range(0.06, 0.1)
		if detail == 0:
			b.tube(PackedVector3Array([from - Vector3.UP * 0.03, at - Vector3.UP * 0.05]), PackedFloat32Array([0.014, 0.009]), 3,
				[BARK_PINE, BARK_PINE])
		_pad(b, rng, at, wide, rng.randf_range(0.1, 0.13), pad_sides, detail)
	return b.commit()


## A bare birch or street tree. Returns {"wood": ArrayMesh, "twigs": ArrayMesh, "lights": PackedVector3Array}.
## The wood has UV.x = 1 on the trunk, so the shader can draw birch bark there.
static func bare_tree(seed_value: int, detail: int) -> Dictionary:
	var rng := _rng(seed_value)
	var wood := Build.new()
	var twigs := Build.new()
	var lights := PackedVector3Array()
	var lean := Vector3(rng.randf_range(-0.04, 0.04), 0.0, rng.randf_range(-0.04, 0.04))
	var bend := Vector3(rng.randf_range(-0.025, 0.025), 0.0, rng.randf_range(-0.025, 0.025))
	var segments: int = [6, 2, 1][detail]
	var sides: int = [6, 4, 3][detail]
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var shades := []
	for i in segments + 1:
		var t := float(i) / segments
		path.append(_trunk_point(t, lean, bend))
		radii.append(lerpf(0.036, 0.006, pow(t, 0.8)))
		shades.append(BARK_BIRCH)
	var first_trunk := wood.points.size()
	wood.tube(path, radii, sides, shades)
	for i in range(first_trunk, wood.points.size()):
		wood.uvs[i] = Vector2(1.0, wood.points[i].y)
	if detail == 2:
		for turn in 2:
			_card(twigs, Vector3(0, 0.3, 0) + lean * 0.3, Vector3.UP, turn * PI * 0.5 + 0.4, 1.0, 0.72, Vector3(0, 0.66, 0))
		return {"wood": wood.commit(), "twigs": twigs.commit(), "lights": lights}
	var limbs := 8 if detail == 0 else 5
	var angle := rng.randf() * TAU
	var crown_centre := Vector3(0, 0.68, 0) + lean * 0.7
	for i in limbs:
		angle += 2.4 + rng.randf_range(-0.35, 0.35)
		var t := lerpf(0.3, 0.86, float(i) / (limbs - 1)) + rng.randf_range(-0.02, 0.02)
		var from := _trunk_point(t, lean, bend)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var reach := lerpf(0.34, 0.16, float(i) / (limbs - 1)) * rng.randf_range(0.85, 1.1)
		var rise := lerpf(0.9, 1.9, float(i) / (limbs - 1))  # Low limbs spread, high limbs climb.
		var dir := (out + Vector3.UP * rise).normalized()
		var length := reach / maxf(Vector2(dir.x, dir.z).length(), 0.3)
		length = minf(length, 0.36)
		var knee := from + dir * length * 0.5 + out * 0.02 - Vector3.UP * 0.015
		var tip := from + dir * length + Vector3.UP * 0.03
		var thick := lerpf(0.036, 0.006, pow(t, 0.8)) * 0.6
		if detail == 0:
			wood.tube(PackedVector3Array([from, knee, tip]), PackedFloat32Array([thick, thick * 0.6, 0.004]), 4,
				[BARK_TWIG.lerp(BARK_BIRCH, 0.5), BARK_TWIG, BARK_TWIG])
			lights.append(from.lerp(knee, 0.5))
			lights.append(knee)
			lights.append(knee.lerp(tip, 0.5))
			lights.append(tip)
			for s in 2:
				var side_angle := angle + (1.0 if s == 0 else -1.0) * rng.randf_range(0.7, 1.2)
				var side_out := Vector3(cos(side_angle), 0.0, sin(side_angle))
				var start := from.lerp(knee, rng.randf_range(0.5, 0.95))
				var side_tip := start + (side_out + Vector3.UP * rng.randf_range(0.5, 1.2)).normalized() * length * rng.randf_range(0.45, 0.7)
				wood.tube(PackedVector3Array([start, side_tip]), PackedFloat32Array([thick * 0.45, 0.003]), 3,
					[BARK_TWIG, BARK_TWIG])
				lights.append(start.lerp(side_tip, 0.5))
				lights.append(side_tip)
				_spray(twigs, rng, start.lerp(side_tip, 0.3), (side_tip - start).normalized(), 0.3, crown_centre)
			_spray(twigs, rng, knee, (tip - knee).normalized(), 0.36, crown_centre)
		else:
			wood.tube(PackedVector3Array([from, tip]), PackedFloat32Array([thick, 0.004]), 3, [BARK_TWIG, BARK_TWIG])
			_spray(twigs, rng, from.lerp(tip, 0.3), (tip - from).normalized(), 0.5, crown_centre)
	# The leader at the top.
	_spray(twigs, rng, _trunk_point(0.72, lean, bend), Vector3.UP, 0.34 if detail == 0 else 0.44, crown_centre)
	lights.append(_trunk_point(0.5, lean, bend))
	lights.append(_trunk_point(0.7, lean, bend))
	lights.append(_trunk_point(0.9, lean, bend))
	return {"wood": wood.commit(), "twigs": twigs.commit(), "lights": lights}


static func _trunk_point(t: float, lean: Vector3, bend: Vector3) -> Vector3:
	return Vector3(0, t * 0.9, 0) + lean * t + bend * sin(t * PI * 1.5)


## Two crossed cards of fine twigs that grow from `root` along `dir`.
static func _spray(twigs: Build, rng: RandomNumberGenerator, root: Vector3, dir: Vector3, size: float,
		crown_centre: Vector3) -> void:
	var grow := (dir + Vector3.UP * 0.5).normalized()
	var turn := rng.randf() * PI
	for i in 2:
		_card(twigs, root, grow, turn + i * PI * 0.5, size * rng.randf_range(0.9, 1.15), size * rng.randf_range(0.9, 1.1),
			crown_centre)


static func _card(twigs: Build, root: Vector3, grow: Vector3, turn: float, wide: float, tall: float,
		crown_centre: Vector3) -> void:
	var across := grow.cross(Vector3.UP)
	if across.length_squared() < 0.01:
		across = Vector3.RIGHT
	across = across.normalized().rotated(grow, turn)
	var corners := [root - across * wide * 0.5, root + across * wide * 0.5,
		root + across * wide * 0.5 + grow * tall, root - across * wide * 0.5 + grow * tall]
	var texture := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var first := twigs.points.size()
	for k in 4:
		# Normals point away from the crown centre, so the whole crown shades like one soft ball.
		var soft: Vector3 = (corners[k] - crown_centre).normalized() * 0.6 + Vector3.UP * 0.4
		twigs.add(corners[k], soft.normalized(), FROST, texture[k])
	twigs.smooth_from = twigs.points.size()
	twigs.index.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))


## Bulbs for a light string, as camera-facing quads. Each bulb is 4 vertices at one point.
## UV holds the corner, colour holds the bulb colour, UV2.x holds a twinkle phase.
static func bulbs(spots: PackedVector3Array, colours: Array, seed_value: int) -> ArrayMesh:
	var rng := _rng(seed_value)
	var points := PackedVector3Array()
	var tints := PackedColorArray()
	var corners := PackedVector2Array()
	var phases := PackedVector2Array()
	var index := PackedInt32Array()
	for i in spots.size():
		var colour: Color = colours[rng.randi() % colours.size()]
		var phase := rng.randf()
		var first := points.size()
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			points.append(spots[i])
			tints.append(colour)
			corners.append(corner)
			phases.append(Vector2(phase, 0.0))
		index.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = phases
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = mesh.get_aabb().grow(0.6)
	return mesh


## Bulb positions spread evenly over the surface of a unit spruce (golden angle steps).
static func spruce_spots(count: int, seed_value: int) -> PackedVector3Array:
	var rng := _rng(seed_value)
	var spots := PackedVector3Array()
	for i in count:
		var share := (i + 0.5) / count
		var y := clampf(1.0 - 0.94 * sqrt(1.0 - share), 0.06, 0.97)  # Equal surface per bulb: dense low down.
		var radius := spruce_profile(y) * rng.randf_range(0.84, 1.0) + 0.012
		var angle := i * 2.399963 + rng.randf_range(-0.2, 0.2)
		spots.append(Vector3(cos(angle) * radius, y + rng.randf_range(-0.012, 0.012), sin(angle) * radius))
	return spots


## A five-point star, 1 unit across, standing in the XY plane.
static func star() -> ArrayMesh:
	var b := Build.new()
	var colour := Color(1.0, 0.82, 0.35, 0.0)
	var front := b.add(Vector3(0, 0, 0.16), Vector3.BACK, colour)
	var back := b.add(Vector3(0, 0, -0.16), Vector3.FORWARD, colour)
	var rim_front := b.points.size()
	for j in 10:
		var angle := PI * 0.5 + TAU * j / 10
		var reach := 0.5 if j % 2 == 0 else 0.21
		b.add(Vector3(cos(angle) * reach, sin(angle) * reach, 0.0), Vector3(cos(angle), sin(angle), 0.6), colour)
	var rim_back := b.points.size()
	for j in 10:
		var angle := PI * 0.5 + TAU * j / 10
		var reach := 0.5 if j % 2 == 0 else 0.21
		b.add(Vector3(cos(angle) * reach, sin(angle) * reach, 0.0), Vector3(cos(angle), sin(angle), -0.6), colour)
	b.fan(front, rim_front, 10)
	b.fan(back, rim_back, 10)
	return b.commit()


## Twig texture for the bare trees: twigs in the alpha channel, with mipmaps.
static func twig_texture(seed_value: int) -> ImageTexture:
	var size := 256
	var rng := _rng(seed_value)
	var cover := PackedFloat32Array()
	cover.resize(size * size)
	var stack := []
	for start in [-0.62, -0.24, 0.1, 0.5]:
		stack.append([Vector2(size * 0.5, size - 1.0), -PI * 0.5 + start, size * rng.randf_range(0.72, 0.9), 2.3, 0])
	while not stack.is_empty():
		var twig: Array = stack.pop_back()
		var at: Vector2 = twig[0]
		var heading: float = twig[1]
		var length: float = twig[2]
		var width: float = twig[3]
		var level: int = twig[4]
		var steps := int(length / 1.5) + 1
		var curl := rng.randf_range(-0.3, 0.3) / steps
		for s in steps:
			var t := float(s) / steps
			if level >= 2:  # Thin twigs hang: the heading turns down as the twig gets thin.
				heading += signf(cos(heading)) * 0.012 * level
			heading += curl + rng.randf_range(-0.03, 0.03)
			at += Vector2(cos(heading), sin(heading)) * 1.5
			_stamp(cover, size, at, maxf(lerpf(width, width * 0.5, t), 0.9))
			var chance: float = [0.085, 0.07, 0.06, 0.0][mini(level, 3)]
			if s > 3 and rng.randf() < chance:
				var side := (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(0.4, 0.9)
				stack.append([at, heading + side, length * (1.0 - t * 0.55) * rng.randf_range(0.4, 0.62), width * 0.62, level + 1])
	var bytes := PackedByteArray()
	bytes.resize(size * size * 2)
	bytes.fill(255)
	for i in size * size:
		bytes[i * 2 + 1] = int(clampf(cover[i], 0.0, 1.0) * 255.0)
	var image := Image.create_from_data(size, size, false, Image.FORMAT_LA8, bytes)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _stamp(cover: PackedFloat32Array, size: int, at: Vector2, width: float) -> void:
	var reach := int(ceil(width * 0.5)) + 1
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var x := int(at.x) + dx
			var y := int(at.y) + dy
			if x < 0 or y < 0 or x >= size or y >= size:
				continue
			var d := Vector2(x + 0.5, y + 0.5).distance_to(at)
			var a := clampf(width * 0.5 + 0.5 - d, 0.0, 1.0)
			if a > cover[y * size + x]:
				cover[y * size + x] = a


## A broken granite ledge with loose stones and a drift overlapping the rim.
## One patch fits in a unit circle. The instance sets its yaw, width and height.
static func granite(seed_value: int) -> ArrayMesh:
	var rng := _rng(seed_value)
	var b := Build.new()
	for k in 7:
		var angle := TAU * k / 6 + rng.randf_range(-0.25, 0.25)
		var centre := Vector3(sin(angle), 0, cos(angle)) * (0.0 if k == 0 else rng.randf_range(0.52, 0.78))
		var width := 0.7 if k == 0 else rng.randf_range(0.18, 0.34)
		var height := width * rng.randf_range(0.68, 1.35)
		var count := rng.randi_range(6, 9)
		var radii := PackedFloat32Array()
		var top := PackedFloat32Array()
		for j in count:
			radii.append(width * rng.randf_range(0.7, 1.12))
			top.append(height * (0.8 + 0.18 * sin(angle + TAU * j / count) + rng.randf_range(-0.09, 0.09)))
		var rock := Color(0.096, 0.12, 0.18, 0.0) * rng.randf_range(0.55, 1.4)
		var foot := b.ring(centre, radii, _fill(count, -0.65), angle, rock * 0.4, -0.1)
		for j in count:
			radii[j] *= rng.randf_range(0.48, 0.91)
		var lip := b.ring(centre, radii, top, angle, rock, 0.4)
		b.band(foot, lip, count)
		var snow := b.ring(centre, radii, top, angle, SNOW_SHADE, 0.3)
		for j in count:
			radii[j] *= 0.8
			top[j] += 0.055
		var shoulder := b.ring(centre, radii, top, angle, SNOW, 1.0)
		b.band(snow, shoulder, count)
		b.fan(b.add(centre + Vector3.UP * (height + 0.065), Vector3.UP, SNOW), shoulder, count)
	return b.commit()
