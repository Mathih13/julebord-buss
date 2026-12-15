extends SceneTree
## Daylight geometry inspection, independent of game materials and HUD.
## godot --path game --resolution 960x540 --script ../tools/city_views.gd -- /tmp/before.glb /tmp/city-views

const VIEWS := {
	"cathedral": [Vector3(2307, 18, -2390), Vector3(2238, 38, -2381)],
	"town_hall": [Vector3(2323, 12, -2421), Vector3(2356, 13, -2449)],
	"terminal": [Vector3(1906, 10, -2260), Vector3(1917, 6, -2295)],
	"kilden": [Vector3(2230, 10, -1595), Vector3(2352, 13, -1603)],
	"oddernes": [Vector3(3294, 56, -3846), Vector3(3320, 32, -3892)],
	"campus": [Vector3(2801, 51, -4266), Vector3(2710, 45, -4311)],
	"university_stop": [Vector3(3100, 55, -4242), Vector3(2986, 34, -4181)],
	"mall": [Vector3(10261, 84, -5958), Vector3(10240, 84, -6040)],
	"varodd": [Vector3(5660, 61, -3800), Vector3(5760, 25, -4115)],
	"otra": [Vector3(2945, 13, -2690), Vector3(2840, 5, -2775)],
	"vesterbrua": [Vector3(1565, 60, -2023), Vector3(1481, 18, -2113)],
	"harbour": [Vector3(1735, 78, -2079), Vector3(1920, 12, -2193)],
	"trekanten": [Vector3(442, 56, -289), Vector3(374, 10, -370)],
	"hanes": [Vector3(7930, 100, -4470), Vector3(7850, 15, -4600)],
}

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[1])
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 54
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.far = 1450
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("a4cbe7")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dfeafa")
	env.ambient_light_energy = 0.48
	env.fog_enabled = true
	env.fog_density = 0.0006
	env.fog_light_color = Color("a4cbe7")
	camera.environment = env
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.rotation_degrees = Vector3(-39, -54, 0)
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 400
	light.light_energy = 0.85
	for label in ["before", "after"]:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var path: String = args[0] if label == "before" else "res://assets/city.glb"
		assert(doc.append_from_file(path, state) == OK)
		var city := doc.generate_scene(state)
		root.add_child(city)
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		for mesh in city.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = material
			if String(mesh.name).begins_with("barrier"):
				mesh.visible = false
		for key in VIEWS:
			camera.look_at_from_position(VIEWS[key][0], VIEWS[key][1])
			camera.force_update_transform()
			await process_frame
			RenderingServer.force_draw(true, 0.016)
			root.get_texture().get_image().save_png(args[1].path_join(key + "-" + label + ".png"))
		city.free()
	quit()
