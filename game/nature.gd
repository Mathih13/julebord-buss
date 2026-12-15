extends Node3D
## NATURE module: the trees and the Christmas decoration along the route.
##
## Where things stand comes from data/nature.json. tools/nature_bake.gd writes that file from the
## laser trees in route.json and from fixed rules along the route. This node only builds what the
## file lists: trees in three levels of detail, light strings, and props from the Kenney holiday kit.
## Nothing here has a collision shape and nothing here is a real light.
##
## Trees are MultiMeshes in a grid. Every tree picks its level from its own distance to the camera
## in the shader, and one level dithers into the next, so the cells never pop.
## The high preset adds a third level for trees by the road.

const Meshes := preload("res://nature_meshes.gd")

const ENABLED := true  # false: no trees and no decoration. The user argument `--nature=on` or `--nature=off` overrides it.
const SHADOWS := true  # Close and middle trees and props cast shadows.
const DATA := "res://data/nature.json"
const KIT := "res://assets/third_party/kenney/holiday-kit/"

# Levels of detail, in metres from the camera.
var close_trees := OS.get_cmdline_user_args().has("--quality=high")
const NEAR_END := 78.0  # With close_trees: the close mesh ends here.
const MID_END := 230.0  # The middle mesh (40 to 330 triangles) ends here. Then the far mesh (10 to 14).
const FAR_END := 1150.0  # Trees dissolve here.
const LOD_FADE := 14.0  # Width of the dither band between two levels.
const NEAR_CELL := 180.0  # Larger cells keep the high preset below 6000 MultiMeshes on Metal.  # Grid size of the MultiMeshes of each level.
const MID_CELL := 215.0
const FAR_CELL := 540.0
const PROP_END := 260.0  # Props dissolve here.
const PROP_CELL := 160.0
const SKIP_PROPS: Array[String] = []  # Kinds of props to leave out, for example ["fence", "cane"].

# Look.
const SNOW_SPARKLE := 1.2  # Glints on the snow of close trees and props.
const NEEDLE_GAIN := 1.0  # Brightness of needles and bark.
const TREE_SINK := 0.2  # Metres every tree stands in the ground, so no root floats on a slope.
const BULB_WARM := Color(1.0, 0.72, 0.38)
const BULB_COLOURS := [Color(1.0, 0.2, 0.16), Color(0.2, 1.0, 0.38), Color(0.28, 0.5, 1.0), Color(1.0, 0.76, 0.22), Color(1.0, 0.3, 0.75)]
const BULB_ENERGY := 3.2  # Light strings on spruces and street trees.
const BULB_SIZE := 0.11  # Radius of the glow of one bulb, metres.
const BULB_COUNT := 96  # Bulbs on one lit spruce.
const BULB_END := 900.0  # Light strings fade out here.
const BIG_BULB_COUNT := 900  # Bulbs on a town Christmas tree.
const BIG_BULB_ENERGY := 4.0
const BIG_BULB_SIZE := 0.17
const STAR_ENERGY := 6.0
const STAR_SIZE := 1.9  # Metres across.
const POOL_ENERGY := 0.55  # Warm light on the snow round a town Christmas tree.
const POOL_RADIUS := 17.0
const LANTERN_GLOW := 3.5

# Props. `size` scales the model to metres. `snow` is the share of snow on the faces that look up.
const PROPS := {
	"snowman": {"models": ["snowman", "snowman-hat"], "size": 1.7, "snow": 0.0},
	"present": {"models": ["present-a-cube", "present-a-rectangle", "present-a-round", "present-b-cube",
		"present-b-rectangle", "present-b-round"], "size": 1.5, "snow": 0.85},
	"reindeer": {"models": ["reindeer"], "size": 1.55, "snow": 0.3},
	"lantern": {"models": ["lantern"], "size": 1.5, "snow": 0.9},
	"bench": {"models": ["bench"], "size": 1.7, "snow": 0.9},
	"sled": {"models": ["sled", "sled-long"], "size": 1.5, "snow": 0.5},
	"cane": {"models": ["candy-cane-red", "candy-cane-green"], "size": 4.6, "snow": 0.4},
	"fence": {"models": ["cabin-fence"], "size": 2.2, "snow": 1.0},
	"nutcracker": {"models": ["nutcracker"], "size": 2.7, "snow": 0.5},
	"rock": {"models": ["rocks-small", "rocks-medium", "rocks-large"], "size": 1.7, "snow": 1.0},
}
const POLE_HEIGHT := 2.1  # Snow sticks beside the road.
const POLE_COLOUR := Color(0.85, 0.2, 0.04)
const POLE_REFLECT := 0.9  # Glow of the reflector bands.

var tree_shader: Shader = load("res://shaders/nature_tree.gdshader")
var twig_shader: Shader = load("res://shaders/nature_twigs.gdshader")
var bulb_shader: Shader = load("res://shaders/nature_bulbs.gdshader")
var prop_shader: Shader = load("res://shaders/nature_prop.gdshader")
var twig_texture: Texture2D
var counts := {}  # For the cost report: what was built.
var part := ""  # What is being built. Every node gets it as metadata, for debug views.
var only := []  # Debug: parts named on the command line.


func _ready() -> void:
	# `--nature=on`, `--nature=off`, or a list of parts to build: trees, lights, props.
	var build := ["trees", "lights", "props"] if ENABLED else []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--nature="):
			var wish := arg.trim_prefix("--nature=")
			build = ["trees", "lights", "props"] if wish == "on" else Array(wish.split(","))
	if not FileAccess.file_exists(DATA):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not (data is Dictionary) or not data.has("trees"):
		push_warning("nature.gd: %s is missing or broken. Run tools/nature_bake.gd." % DATA)
		return
	var groves: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/groves.json"))
	data.trees.append_array(groves.trees)
	data.xmas.append_array(groves.xmas)
	twig_texture = Meshes.twig_texture(7)
	only = build
	if "trees" in build or "trees0" in build or "trees1" in build or "trees2" in build:
		_build_trees(data["trees"])
	if "lights" in build:
		_build_lights(data.get("xmas", []), data.get("big", []))
	if "props" in build:
		_build_props(data.get("props", {}))
		_outcrops(groves.rocks)


# ---------------------------------------------------------------- trees

func _hash(a: float, b: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0)


## Where a tree stands. Light strings use the same rule, so they sit on their tree.
func _tree_transform(x: float, y: float, z: float, height: float, width: float) -> Transform3D:
	var turned := Basis(Vector3.UP, _hash(x, z) * TAU).scaled(Vector3(width, height, width))
	return Transform3D(turned, Vector3(x, y - TREE_SINK, z))


func _tree_material(near: float, far: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = tree_shader
	material.set_shader_parameter("lod_near", near)
	material.set_shader_parameter("lod_far", far)
	material.set_shader_parameter("lod_fade", LOD_FADE)
	material.set_shader_parameter("snow_sparkle", SNOW_SPARKLE)
	material.set_shader_parameter("needle_gain", NEEDLE_GAIN)
	return material


func _twig_material(near: float, far: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = twig_shader
	material.set_shader_parameter("lod_near", near)
	material.set_shader_parameter("lod_far", far)
	material.set_shader_parameter("lod_fade", LOD_FADE)
	material.set_shader_parameter("twigs", twig_texture)
	return material


func _with_material(mesh: ArrayMesh, material: Material) -> ArrayMesh:
	mesh.surface_set_material(0, material)
	return mesh


## Wood and twig cards of a bare tree as one mesh with two surfaces.
func _bare(parts: Dictionary, wood: Material, twigs: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts["wood"].surface_get_arrays(0))
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts["twigs"].surface_get_arrays(0))
	mesh.surface_set_material(0, wood)
	mesh.surface_set_material(1, twigs)
	return mesh


func _build_trees(list: Array) -> void:
	var near_wood := _tree_material(0.0, NEAR_END)
	var mid_start := NEAR_END if close_trees else 0.0
	var mid_wood := _tree_material(mid_start, MID_END)
	var far_wood := _tree_material(MID_END, FAR_END)
	var near_twigs := _twig_material(0.0, NEAR_END)
	var mid_twigs := _twig_material(mid_start, MID_END)
	var far_twigs := _twig_material(MID_END, FAR_END)
	var bare_a := Meshes.bare_tree(3, 0)
	var bare_b := Meshes.bare_tree(8, 0)
	# [meshes, cell size, last metre, casts shadows] per level.
	var levels := [
		[{
			"spruce_tall": _with_material(Meshes.spruce(11, [6, 6, 6, 5, 5, 5, 4, 4, 3, 3], 0), near_wood),
			"spruce_a": _with_material(Meshes.spruce(23, [6, 6, 5, 5, 4, 4, 3], 0), near_wood),
			"spruce_b": _with_material(Meshes.spruce(41, [6, 5, 5, 5, 4, 3, 3], 0), near_wood),
			"spruce_small": _with_material(Meshes.spruce(37, [5, 5, 4, 4, 3], 0), near_wood),
			"pine_a": _with_material(Meshes.pine(5, 0), near_wood),
			"pine_b": _with_material(Meshes.pine(9, 0), near_wood),
			"bare_a": _bare(bare_a, near_wood, near_twigs),
			"bare_b": _bare(bare_b, near_wood, near_twigs),
		}, NEAR_CELL, NEAR_END, SHADOWS],
		[{
			"spruce_tall": _with_material(Meshes.spruce(11, [6, 5, 6, 5, 5, 4, 4, 3, 3], 1), mid_wood),
			"spruce_a": _with_material(Meshes.spruce(23, [5, 6, 5, 5, 4, 3, 3], 1), mid_wood),
			"spruce_small": _with_material(Meshes.spruce(37, [5, 4, 4, 3, 3], 1), mid_wood),
			"pine_a": _with_material(Meshes.pine(5, 1), mid_wood),
			"bare_a": _bare(Meshes.bare_tree(3, 1), mid_wood, mid_twigs),
		}, MID_CELL, MID_END, SHADOWS],
		[{
			"spruce_a": _with_material(Meshes.spruce(1, [], 2), far_wood),
			"pine_a": _with_material(Meshes.pine(5, 2), far_wood),
			"bare_a": _bare(Meshes.bare_tree(3, 2), far_wood, far_twigs),
		}, FAR_CELL, FAR_END, false],
	]
	# Fall back to the "a" mesh where a level has fewer variants.
	var groups := [{}, {}, {}]
	var lit := {}  # "bare_a|cell" -> transforms of the street trees with light strings.
	for i in range(0, list.size() - 5, 6):
		var x: float = list[i]
		var z: float = list[i + 2]
		var height: float = list[i + 3]
		var kind := int(list[i + 5])
		var place := _tree_transform(x, list[i + 1], z, height, list[i + 4])
		var pick := _hash(x * 1.31, z * 0.77)
		var shape := "bare_a" if pick < 0.5 else "bare_b"
		if kind == 0:
			shape = "spruce_tall" if height >= 14.0 else ("spruce_small" if height < 6.5 else ("spruce_a" if pick < 0.5 else "spruce_b"))
		elif kind == 1:
			shape = "pine_a" if pick < 0.5 else "pine_b"
		var custom := Color(_hash(x * 0.71, z * 1.93), 1.0 if kind >= 3 else 0.0, 0.0, 0.0)
		for level in 3:
			if level == 0 and not close_trees:
				continue
			var size: float = levels[level][1]
			var mesh_name := shape if levels[level][0].has(shape) else shape.get_slice("_", 0) + "_a"
			var key := "%s|%d|%d" % [mesh_name, floori(x / size), floori(z / size)]
			if not groups[level].has(key):
				groups[level][key] = []
			groups[level][key].append([place, custom])
		if kind == 4:
			var key := "%s|%d|%d" % [shape, floori(x / FAR_CELL), floori(z / FAR_CELL)]
			if not lit.has(key):
				lit[key] = []
			lit[key].append([place, custom])
	for level in 3:
		if not ("trees" in only or "trees%d" % level in only) or (level == 0 and not close_trees):
			continue
		var meshes: Dictionary = levels[level][0]
		var reach: float = levels[level][2] + levels[level][1] * 0.75 + 20.0
		for key in groups[level]:
			part = "trees%d_%s" % [level, key.get_slice("_", 0)]
			_spawn(meshes[key.get_slice("|", 0)], groups[level][key], reach, levels[level][3])
		counts["tree cells level %d" % level] = groups[level].size()
	counts["trees"] = list.size() / 6
	# Light strings in the street trees: bulbs along the branches of the close mesh.
	var string_material := _bulb_material(BULB_ENERGY, BULB_SIZE)
	var strings := {
		"bare_a": _with_material(Meshes.bulbs(_along(bare_a["lights"], 3), [BULB_WARM], 21), string_material),
		"bare_b": _with_material(Meshes.bulbs(_along(bare_b["lights"], 3), [BULB_WARM], 22), string_material),
	}
	part = "strings"
	for key in lit:
		_spawn(strings[key.get_slice("|", 0)], lit[key], BULB_END + FAR_CELL, false)


## More points between the given ones, so a light string follows the branch.
func _along(spots: PackedVector3Array, repeat: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in spots.size():
		out.append(spots[i])
		for k in range(1, repeat):
			var jitter := Vector3(_hash(i, k) - 0.5, _hash(i, k + 9.0) - 0.5, _hash(i + 4.0, k) - 0.5) * 0.09
			out.append(spots[i] + jitter)
	return out


func _spawn(mesh: Mesh, items: Array, reach: float, shadows: bool) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = items.size()
	for i in items.size():
		many.set_instance_transform(i, items[i][0])
		many.set_instance_custom_data(i, items[i][1])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.visibility_range_end = reach
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("part", part)
	add_child(node)
	return node


# ---------------------------------------------------------------- Christmas lights

func _bulb_material(energy: float, size: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = bulb_shader
	material.set_shader_parameter("energy", energy)
	material.set_shader_parameter("size", size)
	material.set_shader_parameter("far_fade_start", BULB_END * 0.7)
	material.set_shader_parameter("far_fade_end", BULB_END)
	return material


func _build_lights(xmas: Array, big: Array) -> void:
	var material := _bulb_material(BULB_ENERGY, BULB_SIZE)
	var styles := [
		_with_material(Meshes.bulbs(Meshes.spruce_spots(BULB_COUNT, 3), [BULB_WARM], 31), material),
		_with_material(Meshes.bulbs(Meshes.spruce_spots(BULB_COUNT, 5), BULB_COLOURS, 32), material),
	]
	var groups := {}
	for i in range(0, xmas.size() - 5, 6):
		var x: float = xmas[i]
		var z: float = xmas[i + 2]
		var key := "%d|%d|%d" % [int(xmas[i + 5]) % 2, floori(x / FAR_CELL), floori(z / FAR_CELL)]
		if not groups.has(key):
			groups[key] = []
		groups[key].append([_tree_transform(x, xmas[i + 1], z, xmas[i + 3], xmas[i + 4]), Color()])
	part = "xmas"
	for key in groups:
		_spawn(styles[int(key.get_slice("|", 0))], groups[key], BULB_END + FAR_CELL, false)
	counts["lit spruces"] = xmas.size() / 6

	# The town Christmas trees: many bulbs, a star, and warm light on the snow.
	var big_material := _bulb_material(BIG_BULB_ENERGY, BIG_BULB_SIZE)
	big_material.set_shader_parameter("far_fade_start", 1400.0)
	big_material.set_shader_parameter("far_fade_end", 1800.0)
	var big_bulbs := _with_material(Meshes.bulbs(Meshes.spruce_spots(BIG_BULB_COUNT, 9), [BULB_WARM, BULB_WARM, Color(1.0, 0.85, 0.6)], 33), big_material)
	var star_material := StandardMaterial3D.new()
	star_material.albedo_color = Color(1.0, 0.8, 0.3)
	star_material.emission_enabled = true
	star_material.emission = Color(1.0, 0.78, 0.3)
	star_material.emission_energy_multiplier = STAR_ENERGY
	var star_mesh := _with_material(Meshes.star(), star_material)
	var halo_material := _bulb_material(1.6, STAR_SIZE * 1.6)
	halo_material.set_shader_parameter("twinkle", 0.1)
	halo_material.set_shader_parameter("far_fade_start", 1400.0)
	halo_material.set_shader_parameter("far_fade_end", 1800.0)
	var halo_mesh := _with_material(Meshes.bulbs(PackedVector3Array([Vector3.ZERO]), [Color(1.0, 0.8, 0.4)], 1), halo_material)
	var pool_material := ShaderMaterial.new()
	pool_material.shader = load("res://shaders/nature_pool.gdshader")
	pool_material.set_shader_parameter("energy", POOL_ENERGY)
	for i in range(0, big.size() - 4, 5):
		var at := Vector3(big[i], big[i + 1], big[i + 2])
		var height: float = big[i + 3]
		var lights := MeshInstance3D.new()
		lights.mesh = big_bulbs
		lights.transform = _tree_transform(at.x, at.y, at.z, height, big[i + 4])
		lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lights.set_meta("part", "big_bulbs")
		add_child(lights)
		var top := at + Vector3.UP * (height - TREE_SINK + STAR_SIZE * 0.3)
		for turn in 2:  # Two stars at a right angle read as a star from every side.
			var star := MeshInstance3D.new()
			star.mesh = star_mesh
			star.transform = Transform3D(Basis(Vector3.UP, turn * PI * 0.5).scaled(Vector3.ONE * STAR_SIZE), top)
			star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			star.set_meta("part", "star")
			add_child(star)
		var halo := MeshInstance3D.new()
		halo.mesh = halo_mesh
		halo.position = top
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.set_meta("part", "halo")
		add_child(halo)
		var pool := MeshInstance3D.new()
		var quad := PlaneMesh.new()
		quad.size = Vector2.ONE * POOL_RADIUS * 2.0
		pool.mesh = quad
		pool.material_override = pool_material
		pool.position = at + Vector3.UP * 0.12
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pool.set_meta("part", "pool")
		add_child(pool)
	counts["big trees"] = big.size() / 5


# ---------------------------------------------------------------- props

func _prop_material(texture: Texture2D, snow: float, glow: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = prop_shader
	material.set_shader_parameter("lod_far", PROP_END)
	material.set_shader_parameter("lod_fade", LOD_FADE)
	material.set_shader_parameter("snow_cover", snow)
	material.set_shader_parameter("lamp_glow", glow)
	if texture:
		material.set_shader_parameter("colormap", texture)
	return material


## One model of the Kenney kit as a single mesh: scaled to metres, centred, with its foot on the ground.
func _kit_mesh(model: String, size: float, snow: float, glow: float) -> ArrayMesh:
	var scene: PackedScene = load(KIT + model + ".glb")
	if scene == null:
		return null
	var root: Node3D = scene.instantiate()
	var parts := []
	var box := AABB()
	var texture: Texture2D
	var nodes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		nodes.append(root)
	for node in nodes:
		var place := Transform3D()
		var step: Node = node
		while step != root and step is Node3D:
			place = step.transform * place
			step = step.get_parent()
		var moved: AABB = place * node.mesh.get_aabb()
		box = moved if parts.is_empty() else box.merge(moved)
		parts.append([node.mesh, place])
		var source: Material = node.mesh.surface_get_material(0)
		if texture == null and source is BaseMaterial3D:
			texture = source.albedo_texture
	var centre := box.get_center()
	var fit := Transform3D(Basis().scaled(Vector3.ONE * size), Vector3(-centre.x, -box.position.y, -centre.z) * size)
	var tool := SurfaceTool.new()
	for part in parts:
		for surface in part[0].get_surface_count():
			tool.append_from(part[0], surface, fit * part[1])
	root.free()
	var mesh := tool.commit()
	mesh.surface_set_material(0, _prop_material(texture, snow, glow))
	return mesh


## A snow stick: the red pole with two reflector bands that marks the road edge for the plough.
func _pole_mesh() -> ArrayMesh:
	var b := Meshes.Build.new()
	var red := Color(POLE_COLOUR.r, POLE_COLOUR.g, POLE_COLOUR.b, 1.0)
	var band := Color(1.0, 0.95, 0.85, 1.0 - POLE_REFLECT * 0.25)  # Low alpha makes the prop shader glow.
	var heights := [0.0, 0.72, 0.72, 0.8, 0.8, 0.86, 0.86, 0.94, 0.94, 1.0]
	var shades := [red, red, band, band, red, red, band, band, red, red]
	var previous := -1
	for i in heights.size():
		var radius := 0.035 if i < heights.size() - 1 else 0.02
		var ring := b.ring(Vector3.ZERO, Meshes._fill(5, radius), Meshes._fill(5, heights[i] * POLE_HEIGHT), 0.0, shades[i], 0.0)
		if previous >= 0 and i % 2 == 1:
			b.band(previous, ring, 5)
		previous = ring
	var mesh := b.commit()
	var material := _prop_material(null, 0.0, 0.0)
	material.set_shader_parameter("mark_glow", 1.0)
	mesh.surface_set_material(0, material)
	return mesh


func _build_props(props: Dictionary) -> void:
	var reach := PROP_END + PROP_CELL * 0.75 + 10.0
	for kind in props:
		if kind in SKIP_PROPS:
			continue
		var meshes := []
		if kind == "pole":
			meshes.append(_pole_mesh())
		elif PROPS.has(kind):
			var about: Dictionary = PROPS[kind]
			for model in about["models"]:
				var mesh := _kit_mesh(model, about["size"], about["snow"], LANTERN_GLOW if kind == "lantern" else 0.0)
				if mesh:
					meshes.append(mesh)
		if meshes.is_empty():
			continue
		var list: Array = props[kind]
		var groups := {}
		for i in range(0, list.size() - 5, 6):
			var x: float = list[i]
			var z: float = list[i + 2]
			var grow: float = list[i + 4]
			var place := Transform3D(Basis(Vector3.UP, list[i + 3]).scaled(Vector3.ONE * grow), Vector3(x, list[i + 1] - 0.04, z))
			var key := "%d|%d|%d" % [int(list[i + 5]) % meshes.size(), floori(x / PROP_CELL), floori(z / PROP_CELL)]
			if not groups.has(key):
				groups[key] = []
			groups[key].append([place, Color()])
		part = "prop_" + kind
		for key in groups:
			_spawn(meshes[int(key.get_slice("|", 0))], groups[key], reach, SHADOWS)
		counts[kind] = list.size() / 6


func _outcrops(rocks: Array) -> void:
	var groups := {}
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/nature_granite.gdshader")
	material.set_shader_parameter("lod_far", 360.0)
	material.set_shader_parameter("lod_fade", 42.0)
	material.set_shader_parameter("stone", preload("res://assets/third_party/polyhaven/rock_face_03/rock_face_03_ar.webp"))
	var shapes := []
	for i in 3:
		shapes.append(_with_material(Meshes.granite(53 + i * 17), material))
	for i in range(0, rocks.size(), 6):
		var at := Vector3(rocks[i], rocks[i + 1] - 0.17, rocks[i + 2])
		var size := Vector3(rocks[i + 4], rocks[i + 5], rocks[i + 4] * 0.74)
		var axes := Basis(Vector3.UP, rocks[i + 3]) * Basis.from_scale(size)
		var key := Vector3i(floori(at.x / FAR_CELL), floori(at.z / FAR_CELL), (i / 6) % 3)
		if not groups.has(key):
			groups[key] = []
		groups[key].append([Transform3D(axes, at), Color(_hash(at.x, at.z), 0, 0)])
	part = "granite"
	for key in groups:
		_spawn(shapes[key.z], groups[key], 400, SHADOWS)
