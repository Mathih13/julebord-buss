extends RefCounted
## M1 roadside observations, distances in metres along the Entur centreline.
## Signed setback in driving direction (+ right). Keep room for gameplay, even
## where the photographed verge is only a metre from the bus. Render only.
const STEEL := Color("778699")
const SILVER := Color("c3ced6")
const SNOW := Color("eff8ff")
const SOIL := Color("594639")
const DARK := Color("253142")
const LENS := Color("86ffe8")
const AMBER := Color("ffd461")
const RUNS := [
	# from, to, setback, height, construction
	[311, 390, -8.6, 0.84, "rail"],
	[365, 432, 9, 2.2, "stone"],
	[443, 582, -8, 0.9, "rail"],
	[505, 607, 9, 0.85, "rail"],
	[586, 690, -7.6, 1.0, "rail"],
	[607, 695, 7.6, 1.0, "rail"],
	[745, 839, -7.6, 1.0, "rail"],
	[823, 856, 10, 3.6, "stone"],
	[1626, 1666, -11, 4, "stone"],
	[1655, 1715, 9, 0.85, "rail"],
	[1816, 1932, 15, 2.3, "screen"],
	[1922, 2000, -9, 0.9, "rail"],
	[2070, 2164, 10, 3.1, "stone"],
	[2258, 2455, -8.5, 0.9, "rail"],
	[2290, 2630, 9, 1.35, "concrete"],
	[2480, 2980, -23, 11, "rock"],
	[2480, 2900, -8, 0.84, "rail"],
	[2600, 2800, 11, 1.8, "fence"],
	[2979, 3320, -21, 13, "rock"],
	[2930, 3315, -8, 0.88, "rail"],
	[3045, 3190, 11, 1.65, "fence"],
	[3300, 3370, 9, 1.25, "concrete"],
	[3445, 3542, -10, 3.4, "stone"],
	[3490, 3550, 11, 1.7, "fence"],
	[3620, 3710, 10, 0.94, "rail"],
	[3750, 3970, 11, 1.9, "fence"],
	[4595, 4622, -9, 0.72, "hedge"],
	[4705, 4763, -8, 1.05, "fence"],
	[5430, 5575, 7.1, 1.06, "fence"],
	[5590, 5655, -8.2, 0.92, "rail"],
	[5695, 5744, 8.5, 1.65, "white"],
	[5760, 5787, 8.2, 0.7, "hedge"],
	[5886, 5927, -8.6, 0.8, "hedge"],
	[5984, 6032, -8.7, 1.6, "red"],
	[6062, 6113, 9.8, 1.8, "red"],
	[6080, 6204, -9.8, 0.87, "hedge"],
	[6226, 6330, -9, 1.7, "hedge"],
	[6346, 6450, 8, 0.94, "white"],
	[6487, 6572, 8.8, 2, "screen"],
	[6688, 6820, 11, 1.1, "hedge"],
	[6865, 7044, 11, 1.6, "hedge"],
	[7112, 7164, -10, 1.4, "stone"],
	[7254, 7305, 7.6, 1.14, "rail"],
	[7312, 7352, -11, 6.3, "rock"],
	[7325, 7354, 11, 6.8, "rock"],
	[7834, 7880, -11, 5.5, "rock"],
	[8118, 8315, 9, 0.94, "rail"],
	[8472, 8570, -8.2, 0.9, "rail"],
	[8612, 9235, -8.5, 0.84, "rail"],
	[8860, 9205, -20, 2.9, "screen"],
	[9030, 9142, 9, 3.0, "screen"],
	[9142, 9222, 11, 5.2, "rock"],
	[9360, 9438, 10, 0.82, "rail"],
	[9520, 9778, 11, 8.4, "rock"],
	[9520, 9883, 8, 0.85, "rail"],
	[9490, 9780, -23, 2.35, "screen"],
	[9995, 10350, 8.2, 0.9, "rail"],
	[10060, 10323, -21, 4.3, "stone"],
	[10390, 10506, 10, 2.2, "stone"],
	[11622, 12044, 12, 12.8, "rock"],
	[11622, 12064, 8.6, 0.84, "rail"],
	[12064, 12205, 9.1, 0.88, "rail"],
	[12190, 12252, -8.7, 1.0, "rail"],
	[12304, 12340, 9, 1.0, "hedge"],
	[12336, 12390, 9, 1.0, "concrete"],
	[12340, 12393, -8.6, 1.0, "rail"],
	[12429, 12492, 8, 0.84, "rail"],
	[12558, 12674, -8.1, 0.82, "rail"],
	[12735, 12809, 9, 2.15, "screen"],
	[13076, 13182, -8.6, 1.2, "concrete"],
	[13272, 13375, 10, 3.2, "stone"],
	[13442, 13615, -17, 6.1, "rock"],
	[13427, 14140, -8.2, 0.86, "rail"],
	[13742, 13953, -21, 2.6, "red"],
	[13978, 14227, -20, 3.3, "screen"],
	[14009, 14182, 8.8, 0.9, "rail"],
	[14446, 14544, -12, 4.2, "rock"],
	[14576, 14748, -11, 5.8, "rock"],
	[14887, 14972, -10, 4.7, "rock"],
	[15225, 15377, -10, 5.4, "rock"],
	[15304, 15366, 8.4, 0.9, "rail"],
	[15392, 15490, -10, 3.5, "rock"],
	[15442, 15592, 11, 3.2, "rock"],
	[15648, 15710, -10, 1.2, "stone"],
	[15834, 15938, -10, 1.6, "stone"],
	[16044, 16215, -9.2, 1.1, "fence"],
	[16368, 16438, -11, 1.26, "stone"],
	[16546, 16600, -11, 1.1, "fence"]
]
const GANTRIES := [
	[527, "Sentrum", "Vågsbygd"],
	[2505, "Sentrum", "E18"],
	[2753, "E18", "Sentrum"],
	[3120, "Sentrum", "Havn"],
	[5790, "Lund", "UiA"],
	[8690, "E18", "Vige"],
	[9006, "Vige", "Oslo"],
	[9812, "E18", "Søm"],
	[10696, "Oslo", "Søm"],
	[13556, "E18", "Oslo"],
	[14035, "Oslo", "Timenes"]
]
const SIGNALS := [4582, 4660, 4809, 4877, 5148, 5350, 5809, 5876, 5940, 6234, 6640]
var bake: SceneTree
var points := PackedVector3Array()


func build(builder: SceneTree, route: Dictionary) -> void:
	bake = builder
	for i in route.path.size():
		points.append(Vector3(route.path[i][0], route.heights[i] + 0.1, route.path[i][1]))
	_islands()
	# Red cabinet before the Trekanten bay, clear of the shelter.
	var cabinet := _frame(773, 8.7)
	bake._at(cabinet.origin, cabinet.basis, 225)
	bake._box(Vector3(0, 0.92, 0), Vector3(0.93, 2.4, 0.52), Color("ca4227"))
	bake._box(Vector3(0, 2.16, 0), Vector3(1.02, 0.13, 0.65), SNOW)
	bake._box(Vector3(0, 1.59, 0.28), Vector3(0.46, 0.58, 0.06), SILVER)
	# Vesterbrua and the Vige ramp. Offsets on clear verges, deck heights
	# from the upper mesh. The flared heads sit just inside the soffit.
	for pier in [[3370, 10, 6.6], [3408, 13, 6.9], [3576, -13, 10.5], [3660, -12, 12.7], [10345, 10, 8.5]]:
		_flared_pier(pier[0], pier[1], pier[2])
	for row in RUNS:
		_run(row[0], row[1], row[2], row[3], row[4])
	for row in GANTRIES:
		_gantry(row[0], row[1], row[2])
	for s in SIGNALS:
		_signal(s)
	for s in [278, 431, 696, 3418, 3570, 7244, 7928, 8308, 12260, 13035, 14311, 15600, 15748, 15996, 16298, 16444]:
		_yield_sign(s)


func _flared_pier(m: int, x: float, deck: float) -> void:
	var t := _frame(m, x)
	bake._at(t.origin, t.basis, 470)
	var cap := deck - 0.88
	var stone := Color("87909d")
	bake._box(Vector3(0, cap * 0.5 - 1.0, 0), Vector3(1.6, cap + 2.0, 1.75), stone)
	bake._box(Vector3(0, cap, 0), Vector3(4.3, 0.51, 2.04), stone)
	for side in [-1, 1]:
		bake._bar(Vector3(side * 0.48, cap - 2.3, 0), Vector3(side * 1.68, cap - 0.12, 0), 0.85, 1.72, stone)


func _point(m: float) -> Vector3:
	var i := clampi(floori(m / 10.0), 0, points.size() - 2)
	return points[i].lerp(points[i + 1], clampf(m / 10.0 - i, 0.0, 1.0))


func _frame(m: float, x: float) -> Transform3D:
	var forward := _point(m + 4) - _point(m - 4)
	forward.y = 0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	return Transform3D(Basis(right, Vector3.UP, -forward), _point(m) + right * x)


func _run(start: int, end: int, x: float, height: float, style: String) -> void:
	if style == "rock":
		_cliff(start, end, x, height)
		return
	var step := 4 if style in ["rail", "stone", "fence"] else 5
	var count := ceili(float(end - start) / step)
	var last := _frame(start, x)
	for i in range(1, count + 1):
		var next := _frame(lerpf(start, end, float(i) / count), x)
		var delta := next.origin - last.origin
		var length := delta.length()
		if length < 0.5 or length > 9:
			last = next
			continue
		var axes := Basis.looking_at(delta, Vector3.UP)
		bake._at(last.origin.lerp(next.origin, 0.5), axes, 370)
		last = next
		var z := length * 0.5
		if style in ["rail", "fence"]:
			bake._box(Vector3(0, height * 0.38, z), Vector3(0.11, height + 0.65, 0.12), STEEL)
			bake._box(Vector3(0, height - 0.1, 0), Vector3(0.17, 0.23, length + 0.08), SILVER)
			bake._box(Vector3(0, height + 0.04, 0), Vector3(0.19, 0.06, length + 0.08), SNOW)
			if style == "fence":
				for j in 8:
					bake._box(Vector3(0, height * 0.4, z - (j + 0.5) * length / 8), Vector3(0.055, height, 0.06), STEEL)
			elif i % 3 == 0:
				bake._box(Vector3(0, height, z), Vector3(0.23, 0.12, 0.1), AMBER, 0.42)
		elif style == "stone":
			var rows := ceili(height / 0.62)
			var h := height / rows
			for j in range(-1, rows):
				for k in 2:
					var shift := (k - 0.5) * z
					var colour := STEEL.lerp(SOIL, 0.28 + 0.2 * sin(i * 31 + j * 3 + k))
					bake._box(
						Vector3(0, h * (j + 0.5), shift),
						Vector3(0.78 + 0.13 * cos(i * 17 + j + k), h - 0.025, z - 0.025),
						colour
					)
			bake._box(Vector3(0, height, 0), Vector3(0.92, 0.12, length + 0.08), SNOW)
		else:
			var tint: Color = {
				"red": Color("963826"), "white": SNOW, "hedge": Color("22463d"), "screen": SOIL, "concrete": STEEL
			}[style]
			var width := 1.1 if style == "hedge" else 0.34
			bake._box(Vector3(0, height * 0.5 - 0.35, 0), Vector3(width, height + 0.7, length + 0.12), tint)
			bake._box(Vector3(0, height, 0), Vector3(width + 0.09, 0.12, length + 0.1), SNOW)
			if style in ["red", "white", "screen"]:
				for k in 3:
					bake._box(
						Vector3(0, height * 0.5 - 0.2, z - k * length / 3),
						Vector3(0.45, height + 0.45, 0.13),
						tint.lightened(0.14)
					)


## Shared jagged edges on a tapering rock face. Cap the crest with snow and close
## the back into the hill. Triangles use world coordinates like the winter batches.
func _face(a: Vector3, b: Vector3, c: Vector3, outside: Vector3, paint: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.is_zero_approx():
		return
	var flip := n.dot(outside) < 0
	bake.tool.set_normal(-n if flip else n)
	bake.tool.set_color(paint)
	bake.tool.set_uv(Vector2.ZERO)
	for p in [a, c, b] if flip else [a, b, c]:
		bake.tool.add_vertex(p)


func _cliff(start: int, end: int, x: float, height: float) -> void:
	var count := ceili(float(end - start) / 3.4)
	var last := PackedVector3Array()
	for i in range(count + 1):
		var t := _frame(lerpf(start, end, float(i) / count), x)
		bake._at(t.origin, t.basis, 480)
		var into := t.basis.x * signf(x)
		var h := height * clampf(minf(i, count - i) / 5, 0.07, 1.0) * (1.0 + 0.14 * cos(i * 0.7))
		var row := PackedVector3Array()
		for j in 6:
			var rise := -2.0 if j == 0 else h * (j * 0.2 + 0.055 * sin(i * 3.42 + j))
			var depth := 0.54 * j + 0.73 * sin(i * 7.6 + j * 1.7) + 0.31 * cos(j + i * 5.7)
			row.append(t.origin + into * depth + Vector3.UP * rise + t.basis.z * 0.61 * cos(i * 0.63 + j * 1.9))
		row.append(row[5] + Vector3.UP * 0.21 - into * 0.2)
		row.append(row[6] + into * 3.5)
		row.append(t.origin + into * 6.6 - Vector3.UP * 2.0)
		if i > 0:
			for j in range(8):
				var colour := STEEL.lerp(SOIL, 0.46 + 0.27 * sin(i * 7 + j * 4))
				var normal := -into
				if j in [5, 6]:
					colour = SNOW
					normal = Vector3.UP if j == 6 else -into
				if j == 7:
					normal = into
				_face(last[j], row[j], last[j + 1], normal, colour)
				_face(last[j + 1], row[j], row[j + 1], normal, colour.darkened(0.09))
		last = row


## OSM island centres, reduced radii leave the full 13 m M1 ribbon drivable.
const ISLANDS := [
	[279, 270.3, -16.3, 4.8],
	[729, 385.3, -394.2, 10.5],
	[1726, 364, -1246.8, 9],
	[3575, 1484.8, -2250.6, 4.7],
	[7237, 3055.4, -4295.5, 2.3],
	[7319, 3124.5, -4340.7, 2.4],
	[7972, 3655.8, -4127.6, 6.5],
	[8333, 3604.3, -3943.9, 6.7],
	[12273, 7215.3, -4034.9, 5.1],
	[13058, 7777.2, -4462.8, 3.9],
	[14334, 8818.5, -4994.2, 2.5],
	[15622, 9936, -5339.1, 3.9],
	[15766, 10011.6, -5458.7, 4.1],
	[16019, 10041.5, -5697.8, 4.1],
	[16319, 10178.5, -5936.5, 7],
	[16463, 10327.7, -5958.9, 7]
]


func _islands() -> void:
	for item in ISLANDS:
		var centre := Vector3(item[1], _point(item[0]).y, item[2])
		bake._at(centre, Basis.IDENTITY, 300)
		for i in 24:
			var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24)
			var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 24)
			var p := centre + a * float(item[3]) + Vector3.UP * 0.34
			var q := centre + b * float(item[3]) + Vector3.UP * 0.34
			_face(centre + Vector3.UP * 0.82, p, q, Vector3.UP, SNOW)
			_face(p, q, q - Vector3.UP * 1.6, a, STEEL)
			_face(p, q - Vector3.UP * 1.6, p - Vector3.UP * 1.6, a, STEEL)


func _gantry(m: float, left: String, right: String) -> void:
	var t := _frame(m, 0)
	bake._at(t.origin, t.basis, 550)
	for side in [-1, 1]:
		bake._box(Vector3(side * 8.9, 3.8, 0), Vector3(0.28, 10.4, 0.32), STEEL)
		var x: float = side * 3.32
		bake._box(Vector3(x, 8.34, 0.21), Vector3(6.43, 1.94, 0.16), DARK)
		bake._box(Vector3(x, 8.34, 0.31), Vector3(6.28, 1.79, 0.07), AMBER, 0.28)
		_text(Vector3(x, 8.56, 0.366), left if side < 0 else right, 0.009)
		for j in [-1, 1]:
			bake._bar(Vector3(x, 8.06, 0.37), Vector3(x + j * 0.22, 7.79, 0.37), 0.1, 0.08, DARK)
		bake._box(Vector3(x, 7.85, 0.37), Vector3(0.09, 0.41, 0.09), DARK)
	for y in [8.0, 8.87]:
		bake._box(Vector3(0, y, 0), Vector3(18, 0.18, 0.24), SILVER)
	for j in 18:
		bake._bar(Vector3(j - 9, 8.0, 0), Vector3(j - 8, 8.87, 0), 0.09, 0.09, STEEL)


func _text(pos: Vector3, words: String, scale: float) -> void:
	var text := TextMesh.new()
	text.font = preload("res://assets/third_party/google-fonts/barlow-condensed/BarlowCondensed-Bold.ttf")
	text.font_size = 80
	text.pixel_size = scale
	text.text = words
	text.depth = 0
	bake.tool.set_color(DARK)
	bake.tool.set_uv(Vector2.ZERO)
	bake.tool.set_normal(bake.frame.basis.z)
	for p in text.get_faces():
		bake.tool.add_vertex(bake.frame * (pos + p))


func _signal(m: float) -> void:
	var t := _frame(m, 7.36)
	bake._at(t.origin, t.basis, 260)
	bake._box(Vector3(0, 1.75, 0), Vector3(0.14, 4.8, 0.14), STEEL)
	bake._box(Vector3(0, 3.2, 0.12), Vector3(0.53, 1.48, 0.34), DARK)
	for i in 3:
		var y := 2.76 + i * 0.44
		bake._box(Vector3(0, y, 0.3), Vector3(0.29, 0.29, 0.08), LENS if i == 0 else STEEL, 1.1 if i == 0 else 0.0)
		bake._box(Vector3(0, y + 0.17, 0.39), Vector3(0.41, 0.055, 0.31), DARK)


func _yield_sign(m: float) -> void:
	var t := _frame(m, 8.7)
	bake._at(t.origin, t.basis, 250)
	bake._box(Vector3(0, 1.4, 0), Vector3(0.12, 3.8, 0.12), STEEL)
	for j in 2:
		var r := 0.71 if j == 0 else 0.48
		bake.tool.set_color(Color("ce2830") if j == 0 else SNOW)
		bake.tool.set_uv(Vector2(0.17, 0))
		bake.tool.set_normal(t.basis.z)
		for p in [Vector2(-1, 0.57), Vector2(1, 0.57), Vector2(0, -1.15)]:
			bake.tool.add_vertex(t * Vector3(p.x * r, 2.93 + p.y * r, 0.12 + j * 0.02))
