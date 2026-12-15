extends SceneTree
## Uncapped benchmark and photo tour. See README for the commands.
## The fixed 60 Hz clock controls animation time. Explicit draws skip desktop
## presentation so a compositor or display refresh cannot pace the benchmark.

const POINTS := [300, 1150, 4500, 7500, 9100, 11400, 12700]
const TOUR := [0, 180, 300, 580, 755, 805, 1150, 2400, 3220, 3810, 4170, 4330, 4500, 4730, 4800, 5090, 5470, 6100, 7500,
	8550, 9100, 9250, 9760, 10500, 11120, 11200, 11220, 11235, 11240, 11245, 11260, 11400, 11990, 12700, 13700, 15100]
var game: Node
var folder := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			folder = arg.trim_prefix("--frames=")
	if folder and DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Cannot create " + folder)
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if folder.is_empty():
		root.scaling_3d_scale = 2.0
	RenderingServer.render_loop_enabled = false
	process_frame.connect(func(): RenderingServer.force_draw(false, 1.0 / 60.0))
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	game = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("graphics_test_%d.json" % OS.get_process_id())
	root.add_child(game)
	for i in (10 if folder.is_empty() else 72):
		await process_frame
	if folder:
		snap("menu")
	game._on_name_submitted("Snøpatruljen")
	if folder:
		for i in 50:
			await process_frame
		snap("select")
		if not OS.get_cmdline_user_args().has("--actions"):
			for vehicle in [1, 2]:
				game._pick_vehicle(vehicle)
				for i in 42:
					await process_frame
				snap("select%d" % vehicle)
			game._pick_vehicle(0)
	game._confirm_vehicle()
	game.state = game.State.PLAY
	if folder and OS.get_cmdline_user_args().has("--actions"):
		await actions()
		await finish()
		return
	game.set_physics_process(false)
	game.bus.set_physics_process(false)
	print("Viewport ", root.size, ", 3D scale ", root.scaling_3d_scale)
	for point in (POINTS if folder.is_empty() else TOUR):
		place(point)
		for i in (50 if folder.is_empty() else 32):
			await process_frame
		if folder:
			snap(str(point))
			continue
		var gpu := PackedFloat64Array()
		var start := Time.get_ticks_usec()
		for i in 120:
			await process_frame
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		gpu.sort()
		print("%dm GPU median %.3f ms p90 %.3f ms wall mean %.3f ms" % [point, gpu[60], gpu[108], (Time.get_ticks_usec() - start) / 120000.0])
	if folder:
		game._end_round()
		game.set_physics_process(true)
		for i in 100:
			await process_frame
		snap("results")
		DirAccess.remove_absolute(game.save_path)
	await finish()


func finish() -> void:
	for player in game.audio.values():
		player.stop()
	game.queue_free()
	await create_timer(0.1).timeout
	quit()


func place(metres: float) -> void:
	game.offset_now = metres
	var at: Vector3 = game.curve.sample_baked(metres)
	var aim: Vector3 = game.curve.sample_baked(metres + 5)
	aim.y = at.y
	game.bus.look_at_from_position(at, aim)
	game.bus.speed = 42
	game.camera_heading = game.bus.forward()
	game.tube_camera = float(game._in_tunnel())
	game._move_camera(1.0)
	game._move_traffic(0.0)
	game._update_hud()
	if game.sky_fx.env:
		game.sky_fx._blend_tunnel(1.0)


func snap(label: String) -> void:
	var path := folder.path_join(label + ".png")
	if root.get_texture().get_image().save_png(path) != OK:
		push_error("Cannot save " + path)
		quit(1)


## Run with --fixed-fps 60 and -- --frames=<dir> --actions.
func actions() -> void:
	for i in 118:
		await physics_frame
		if i in [41, 49, 68]:
			snap("board%d" % i)
	place(318)
	game.bus.speed = 26
	Input.action_press("gass")
	Input.action_press("hoyre")
	Input.action_press("handbrems")
	for i in 82:
		await physics_frame
		if i == 3:
			Input.action_release("hoyre")
			Input.action_press("venstre")
		if i in [17, 36, 53, 69, 80]:
			print("tick ", i, " drift ", game.bus.drifting, " boost ", game.bus.boost_left)
			snap("slide%d" % i)
		if i == 54:
			Input.action_release("handbrems")
			Input.action_release("venstre")
	game.bus.settle()
	game.bus.boost_left = 0
	var ramp: Dictionary = game.items.filter(func(it): return it.kind == "ramp")[0]
	place(ramp.along - 35)
	for i in 138:
		await physics_frame
		if i in [6, 47, 58, 69, 79, 91, 111, 119]:
			print("tick ", i, " air ", game.bus.airborne)
			snap("ramp%d" % i)
	Input.action_release("gass")
	game.bus.settle()
	# Stage a car hit through the regular gameplay callback.
	place(1180)
	var car: Node3D = game.traffic[0].node
	car.position = game.bus.position + game.bus.forward() * 6
	game._hit_car(car, "trafikk")
	for i in 42:
		await physics_frame
		if i in [3, 7, 13, 21]:
			snap("crash%d" % i)
	game._end_round()
	for i in 120:
		await physics_frame
	snap("results")
	DirAccess.remove_absolute(game.save_path)
