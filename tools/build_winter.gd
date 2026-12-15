extends SceneTree
## Render-only additions. Read the imported deck and facade coordinates and batch
## the geometry spatially. No data download, physics body, or city rebuild needed.
const OUT := "res://assets/winter.scn"
const INK := Color("182439")
const STEEL := Color("495878")
const ICE := Color("e3f5ff")
const GOLD := Color("ffbf5a")
const TEAL := Color("39f6ed")
const LAMPS := [Color("ff486b"), Color("36defa"), Color("42ffad")]
const CELL := 160.0
const TUBE := 18.0  # TUNNEL_WIDTH and DECK_WIDTH in build_city.py. Only the M1 uses these widths.
const DECK := 13.0
const SPACING := 9.5

var kit := preload("res://sky.gd").new()
var batches := {}
var tool: SurfaceTool
var frame := Transform3D.IDENTITY

func _initialize() -> void:
	var city: Node3D = load("res://assets/city.glb").instantiate()
	_spans(city)
	_fronts(city)
	preload("street_furniture.gd").new().build(self, JSON.parse_string(FileAccess.get_file_as_string("res://data/route.json")))
	var scene := Node3D.new()
	scene.name = "Winter"
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sky_lamp.gdshader")
	mat.set_shader_parameter("glow_energy", 4.0)
	var triangles := 0
	for key in batches:
		var mesh := MeshInstance3D.new()
		tool = batches[key]
		tool.index()
		mesh.mesh = tool.commit()
		triangles += mesh.mesh.surface_get_array_index_len(0) / 3
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visibility_range_end = key.z
		scene.add_child(mesh, true)
		mesh.owner = scene
	var packed := PackedScene.new()
	var result := packed.pack(scene)
	if result == OK:
		result = ResourceSaver.save(packed, OUT, ResourceSaver.FLAG_COMPRESS)
	print("winter: ", triangles, " triangles in ", batches.size(), " batches, ", error_string(result))
	scene.free()
	kit.free()
	city.free()
	quit(result)


func _at(origin: Vector3, axes: Basis, reach: int) -> void:
	frame = Transform3D(axes, origin)
	var key := Vector3i(floori(origin.x / CELL), floori(origin.z / CELL), reach)
	if not batches.has(key):
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		batches[key] = batch
	tool = batches[key]


func _box(p: Vector3, size: Vector3, colour: Color, glow := 0.0, angle := 0.0) -> void:
	kit._box(tool, frame * p, size, colour, Vector2(glow, 0), frame.basis * Basis(Vector3.BACK, angle))


func _bar(a: Vector3, b: Vector3, width: float, depth: float, colour: Color, glow := 0.0) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.BACK if absf(axis.z) < 0.1 else Vector3.UP).normalized()
	var axes := Basis(side, axis, side.cross(axis))
	kit._box(tool, frame * ((a + b) * 0.5), Vector3(width, a.distance_to(b) + 0.02, depth), colour, Vector2(glow, 0), frame.basis * axes)


func _star(p: Vector3, radius: float) -> void:
	kit._star(tool, [], frame * p, frame.basis.x, frame.basis.z, radius)


## build_city.py writes each deck quad as L0 R1 R0, L0 L1 R1 after Godot import, and cuts the decks into map
## chunks. Join the pieces again, so a tunnel has portals only at its real ends. Other roads stay plain.
func _spans(city: Node) -> void:
	var tubes: Array = []
	var bridges: Array = []
	for node in city.find_children("span_deck*", "MeshInstance3D", true, false):
		var arrays: Array = node.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, ids.size(), 6):
			var left := v[ids[i]]
			var right := v[ids[i + 2]]
			var width := left.distance_to(right)
			var list: Array = tubes if absf(width - TUBE) < 0.15 else bridges if absf(width - DECK) < 0.15 else []
			var side := (right - left).normalized()
			var axes := Basis(side, Vector3.UP, side.cross(Vector3.UP))
			list.append([Transform3D(axes, (left + right) * 0.5), Transform3D(axes, (v[ids[i + 4]] + v[ids[i + 1]]) * 0.5)])
	var route: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/route.json"))
	var start := Vector3(route.path[0][0], route.heights[0], route.path[0][1])
	var number := 0
	for span in _join(tubes, start):
		_tunnel(span, LAMPS[number % LAMPS.size()], number)
		number += 1
	for span in _join(bridges, start):
		_bridge(span)
	print("winter: ", number, " tunnels")


## Chains quads whose ends meet, then keeps a frame every SPACING metres.
func _join(quads: Array, start: Vector3) -> Array:
	var chains: Array = []
	while not quads.is_empty():
		var chain: Array = quads.pop_back()
		var grown := true
		while grown:
			grown = false
			for i in quads.size():
				if quads[i][0].origin.distance_to(chain[-1].origin) < 0.3:
					chain.append(quads[i][1])
				elif quads[i][1].origin.distance_to(chain[0].origin) < 0.3:
					chain.push_front(quads[i][0])
				else:
					continue
				quads.remove_at(i)
				grown = true
				break
		var span: Array[Transform3D] = [chain[0]]
		for frame_at in chain.slice(1, -1):
			if frame_at.origin.distance_to(span[-1].origin) >= SPACING and frame_at.origin.distance_to(chain[-1].origin) > SPACING * 0.5:
				span.append(frame_at)
		span.append(chain[-1])
		chains.append(span)
	chains.sort_custom(func(a, b): return a[0].origin.distance_to(start) < b[0].origin.distance_to(start))
	for span in chains:
		print("  span ", snappedf(span[0].origin.distance_to(span[-1].origin), 1), " m, ", span.size(), " frames, at ", span[0].origin.round())
	return chains


func _tunnel(span: Array[Transform3D], colour: Color, number: int) -> void:
	for i in span.size():
		_at(span[i].origin, span[i].basis, 450)
		var portal := i == 0 or i == span.size() - 1
		if portal:
			_box(Vector3(0, 8.1, 0), Vector3(22, 2.35, 2.6), STEEL)
			_box(Vector3(0, 9.33, 0), Vector3(22.3, 0.24, 2.9), ICE)
			_box(Vector3(0, 7.18, 0), Vector3(18.8, 0.16, 2.8), colour, 1.0)
			_star(Vector3(0, 8.25, 1.4 if i == 0 else -1.4), 1.0)
		for side in [-1.0, 1.0]:
			var x: float = side * 8.66
			if portal:
				_box(Vector3(side * 9.99, 3.2, 0), Vector3(2.25, 8, 2.6), STEEL)
				_box(Vector3(side * 9.7, 3.6, 0), Vector3(0.24, 7.2, 2.8), colour, 1.0)
				# Faceted portal haunches outside the driving clearance.
				_bar(Vector3(side * 8.92, 4.1, 0), Vector3(side * 6.24, 6.96, 0), 1.04, 2.52, STEEL)
				var face := 1.36 if i == 0 else -1.36
				_bar(Vector3(side * 8.86, 4.06, face), Vector3(side * 6.15, 7.03, face), 0.21, 0.16, ICE, 0.25)
				# A concrete apron flares from the jamb into the cut.
				_bar(Vector3(side * 10.1, 2.5, 0), Vector3(side * 13.5, 0.4, face * 4), 1.15, 5.5, STEEL)
			if i + 1 < span.size():
				var end := frame.affine_inverse() * span[i + 1]
				# Twin ceiling runs in the wide south-west and eastern bores.
				if number != 1:
					var lamp := Vector3(side * 3.7, 6.8, 0)
					_bar(lamp, lamp.lerp(end * lamp, 0.58), 0.18, 0.11, ICE, 0.73)
				if i % 15 == 8 and side < 0:
					_box(Vector3(x, 1.28, 0), Vector3(0.46, 2.6, 1.6), INK)
					_box(Vector3(x + 0.25, 1.2, 0), Vector3(0.1, 2.4, 1.28), Color("188262"))
					_box(Vector3(x + 0.25, 2.56, 0), Vector3(0.16, 0.24, 1.5), TEAL, 0.65)
				for y in [0.36, 4.05]:
					var p := Vector3(x, y, 0)
					_bar(p, end * p, 0.32, 0.32, INK)
					p.x -= side * 0.16
					_bar(p, end * p, 0.065, 0.066, colour, 0.66)
			if i % 3 == 0 or portal:
				var foot := Vector3(x, 0, 0)
				var elbow := Vector3(x, 4.22, 0)
				var top := Vector3(side * 6.18, 6.66, 0)
				for layer in 2:
					var width := 0.64 if layer == 0 else 0.14
					var depth := 0.55 if layer == 0 else 0.60
					var tint := INK if layer == 0 else colour
					var glow := 0.0 if layer == 0 else 1.15
					_bar(foot, elbow, width, depth, tint, glow)
					_bar(elbow, top, width, depth, tint, glow)
					_bar(top, Vector3(side * (0.0 if layer == 0 else 3.6), top.y, 0), width, depth, tint, glow)
				if i % 9 == 0:
					_star(Vector3(side * 5.35, 5.72, 0), 0.65)


func _bridge(span: Array[Transform3D]) -> void:
	var steps := span.size() - 1
	for i in span.size():
		_at(span[i].origin, span[i].basis, 850)
		for side in [-1.0, 1.0]:
			var x: float = 6.67 * side
			# Lundsbroa has pairs of lanterns on curved arms above the railing.
			if steps == 16 and i % 4 == 2:
				_box(Vector3(x, 3.7, 0), Vector3(0.14, 6.3, 0.14), INK)
				for arm in [-1, 1]:
					var tip := Vector3(x + arm * 0.89, 6.47, 0)
					_bar(Vector3(x, 6.84, 0), tip, 0.09, 0.09, INK)
					_box(tip, Vector3(0.46, 0.12, 0.46), INK)
					_box(tip - Vector3.UP * 0.24, Vector3(0.32, 0.37, 0.32), GOLD, 1.1)
			if i < steps:
				var end := frame.affine_inverse() * span[i + 1]
				for y in [1.25, 1.73]:
					var p := Vector3(x, y, 0)
					_bar(p, end * p, 0.13, 0.13, ICE if y > 1.5 else TEAL, 0.12 if y > 1.5 else 0.63)
			_box(Vector3(x, 1.34, 0), Vector3(0.17, 1.08, 0.18), STEEL)
			_box(Vector3(x, 1.95, 0), Vector3(0.21, 0.26, 0.22), GOLD, 1.4)


# Facade coordinates come from the importer. Work in each facade's own metric
# frame, with +Z towards the street and Y = 0 on the building's ground line.
const CANVAS := [Color("c72443"), Color("117962"), Color("15558d"), Color("92325b")]
const SHOPS := ["KAKAO", "GLØGG", "BAKST", "JULELYS", "KAFFE", "GAVER"]
var lettering := {}

func _fronts(city: Node) -> void:
	var route: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/route.json"))
	var grid := {}
	for p in route.path:
		var point := Vector2(p[0], p[1])
		var key := Vector2i((point / 40).floor())
		for x in range(key.x - 1, key.x + 2):
			for y in range(key.y - 1, key.y + 2):
				var cell := Vector2i(x, y)
				if not grid.has(cell):
					grid[cell] = PackedVector2Array()
				grid[cell].append(point)

	var done := {}
	for block in city.find_children("buildings*", "MeshInstance3D", true, false):
		var a: Array = block.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normal: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var size: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var info: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM1]
		var extra: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
		for j in verts.size():
			if uv[j].x > 0.01 or uv[j].y > 0 or size[j].x < 4 or size[j].y < 3 or info[j * 4 + 2] > 0.5:
				continue
			var n := Vector3(normal[j].x, 0, normal[j].z).normalized()
			if n.length() < 0.9:
				continue
			var id := [verts[j], n]
			if done.has(id):
				continue
			done[id] = true
			var right := Vector3.UP.cross(n)
			var base := verts[j] - Vector3.UP * uv[j].y
			var width := size[j].x
			var mid := base + right * width * 0.5
			var centre := Vector2(mid.x, mid.z)
			var best := 27.0
			for p in grid.get(Vector2i((centre / 40).floor()), []):
				var d: Vector2 = p - centre
				if d.dot(Vector2(n.x, n.z)) > 2.0:
					best = minf(best, d.length())
			if best >= 27:
				continue
			# On tight corners the back of the chase camera swings closer
			# to the facade than the bus. Reserve both ends of the frontage.
			for edge in [base, base + right * width]:
				var endpoint := Vector2(edge.x, edge.z)
				for p in grid.get(Vector2i((endpoint / 40).floor()), []):
					best = minf(best, endpoint.distance_to(p))
			if best < 5.9:
				continue
			_at(base, Basis(right, Vector3.UP, n), 220)
			var variety := floori(extra[j * 4 + 3] * 1000) + absi(roundi(mid.x + mid.z))
			var schedule := roundi(info[4 * j + 3])
			_facade(width, size[j].y, schedule, variety, best)


func _facade(width: float, height: float, schedule: int, variant: int, gap: float) -> void:
	var style := schedule % 16
	var floors := maxf(1, schedule >> 4)
	var balconies := style == 6 or style == 14
	var pitch := height / floors
	var middle := width * 0.5
	var trim := Color("dfe1ed") if variant % 2 else Color("465771")
	# Projecting cornice, coping and downpipes.
	_box(Vector3(middle, height - 0.18, 0.11), Vector3(width, 0.26, 0.36), trim)
	_box(Vector3(middle, height, 0.14), Vector3(width, 0.16, 0.48), ICE)
	_box(Vector3(0.23, height * 0.5, 0.1), Vector3(0.13, height, 0.14), STEEL)
	if floors < 2 or pitch < 2.6:
		return
	for level in range(1, mini(6, int(floors))):
		var y := pitch * level
		_box(Vector3(middle, y, 0.08), Vector3(width, 0.16, 0.24), trim)
		if not balconies or gap < 5 or width < 6 or (variant + level) % 3 == 0:
			continue
		var count := maxi(1, floori(width / 9))
		for k in count:
			if (k + variant) % 3 == 1:
				continue
			var x := width * (k + 0.5) / count
			var w := minf(4.7, width * 0.6 / count)
			_box(Vector3(x, y + 0.12, 0.53), Vector3(w, 0.22, 1.16), STEEL)
			_box(Vector3(x, y + 0.26, 0.57), Vector3(w + 0.12, 0.11, 1.24), ICE)
			_box(Vector3(x, y + 0.63, 1.03), Vector3(w, 0.64, 0.09), CANVAS[(variant + k) % 4])
			for side in [-1, 1]:
				_box(Vector3(x + side * w * 0.49, y + 0.69, 0.51), Vector3(0.08, 0.81, 1.04), INK)
			for post in 5:
				_box(Vector3(x + (post - 2) * w * 0.245, y + 0.7, 1.1), Vector3(0.06, 0.85, 0.07), INK)
			_box(Vector3(x, y + 1.14, 1.08), Vector3(w, 0.11, 0.18), ICE)
			if (variant + k + level) % 2 == 0:
				_box(Vector3(x, y + 1.05, 1.12), Vector3(w, 0.04, 0.06), GOLD, 0.66)
	if style != 9 or pitch <= 3 or width < 6.5 or gap < 7.2:
		return
	var stalls := maxi(1, roundi((width - 1.4) / 6.8))
	var span := (width - 1.4) / stalls
	for j in stalls:
		var x := 0.7 + (j + 0.5) * span
		var tint: Color = CANVAS[(variant + j) % CANVAS.size()]
		var y := minf(3.45, pitch - 0.46)
		var w := span - 0.16
		# Sloping canopy with a striped valance and a warm strip underneath.
		kit._box(tool, frame * Vector3(x, y, 0.58), Vector3(w, 0.14, 1.32), tint, Vector2.ZERO,
			frame.basis * Basis(Vector3.RIGHT, 0.32))
		_box(Vector3(x, y - 0.22, 1.14), Vector3(w, 0.31, 0.14), tint, 0.11)
		_box(Vector3(x, y - 0.39, 1.15), Vector3(w, 0.06, 0.16), GOLD, 0.93)
		var stripes := ceili(w / 0.73)
		for i in stripes:
			_box(Vector3(x + w * ((i + 0.5) / stripes - 0.5), y - 0.22, 1.22), Vector3(w / stripes * 0.47, 0.3, 0.04), ICE, 0.16)
		if (j == 0 and variant % 4 != 0) or j % 4 == 3:
			_sign(x - span * 0.42, y + 1.18, tint, SHOPS[(variant + j) % SHOPS.size()])


func _sign(x: float, y: float, tint: Color, words: String) -> void:
	_box(Vector3(x, y + 0.85, 1.09), Vector3(0.1, 0.13, 2.23), INK)
	_box(Vector3(x, y, 1.28), Vector3(0.21, 1.53, 2.2), GOLD, 0.42)
	_box(Vector3(x, y, 1.28), Vector3(0.24, 1.4, 2.07), tint, 0.12)
	if not lettering.has(words):
		var letters := TextMesh.new()
		letters.font = preload("res://assets/third_party/google-fonts/barlow-condensed/BarlowCondensed-Bold.ttf")
		letters.font_size = 64
		letters.pixel_size = 0.01
		letters.text = words
		letters.depth = 0
		lettering[words] = letters.get_faces()
	var points: PackedVector3Array = lettering[words]
	for side in [-1, 1]:
		var turn := frame.basis * Basis(Vector3.UP, side * PI * 0.5)
		tool.set_color(ICE)
		tool.set_uv(Vector2(0.75, 0))
		tool.set_normal(turn.z)
		var origin := frame * Vector3(x + side * 0.13, y, 1.28)
		for p in points:
			tool.add_vertex(origin + turn * p)
