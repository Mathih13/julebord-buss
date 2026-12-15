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

var kit := preload("res://sky.gd").new()
var batches := {}
var tool: SurfaceTool
var frame := Transform3D.IDENTITY

func _initialize() -> void:
	var city: Node3D = load("res://assets/city.glb").instantiate()
	_spans(city.find_child("span_deck*", true, false).mesh)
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


func _spans(deck: ArrayMesh) -> void:
	# build_city.py writes each quad as L0 R1 R0, L0 L1 R1 after Godot import.
	var arrays := deck.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var tunnel := -1
	var span: Array[Transform3D] = []
	for i in range(0, ids.size(), 6):
		var left := v[ids[i]]
		var right := v[ids[i + 2]]
		var side := (right - left).normalized()
		var axes := Basis(side, Vector3.UP, side.cross(Vector3.UP))
		span.append(Transform3D(axes, (left + right) * 0.5))
		if i + 6 < ids.size() and v[ids[i + 4]].distance_to(v[ids[i + 6]]) < 0.1:
			continue
		span.append(Transform3D(axes, (v[ids[i + 4]] + v[ids[i + 1]]) * 0.5))
		if left.distance_to(right) > 16:
			tunnel += 1
			_tunnel(span, LAMPS[tunnel % LAMPS.size()])
		else:
			_bridge(span)
		span.clear()


func _tunnel(span: Array[Transform3D], colour: Color) -> void:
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
			if i + 1 < span.size():
				var end := frame.affine_inverse() * span[i + 1]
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
	var towers := [roundi(steps * 0.22), roundi(steps * 0.78)]
	for i in span.size():
		_at(span[i].origin, span[i].basis, 850)
		if steps >= 34 and i in towers:
			_box(Vector3(0, 14.0, 0), Vector3(15.5, 1.25, 1.0), STEEL)
			_box(Vector3(0, 14.68, 0), Vector3(15.6, 0.15, 1.16), ICE)
			_star(Vector3(0, 12.1, 0), 1.62)
		for side in [-1.0, 1.0]:
			var x: float = 6.67 * side
			if i < steps:
				var end := frame.affine_inverse() * span[i + 1]
				for y in [1.25, 1.73]:
					var p := Vector3(x, y, 0)
					_bar(p, end * p, 0.13, 0.13, ICE if y > 1.5 else TEAL, 0.12 if y > 1.5 else 0.63)
			_box(Vector3(x, 1.34, 0), Vector3(0.17, 1.08, 0.18), STEEL)
			_box(Vector3(x, 1.95, 0), Vector3(0.21, 0.26, 0.22), GOLD, 1.4)
			if steps < 34 or i not in towers:
				continue
			_box(Vector3(x, 8.0, 0), Vector3(1.1, 20, 1.5), STEEL)
			_box(Vector3(x, 9.7, 0), Vector3(0.22, 16.9, 1.6), TEAL, 0.9)
			_box(Vector3(x, 18.18, 0), Vector3(1.15, 0.38, 1.6), ICE, 1.0)
			for direction in [-1, 1]:
				for cable in range(2, mini(16, towers[0]), 2):
					var target := frame.affine_inverse() * span[i + direction * cable]
					_bar(Vector3(x, 14.4 + cable * 2.7 / towers[0], 0), target * Vector3(x, 1.1, 0), 0.083, 0.083, GOLD, 0.52)
