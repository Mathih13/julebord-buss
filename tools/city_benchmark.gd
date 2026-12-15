extends SceneTree
## godot --path game --max-fps 1000 --disable-vsync --resolution 1920x1080 --script ../tools/city_benchmark.gd -- /tmp/before

func _initialize() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(dir)
	var main: Node = load("res://main.tscn").instantiate()
	main.save_path = "user://city_benchmark.json"
	root.add_child(main)
	await physics_frame
	main._start_round("Test")
	main.set_physics_process(false)
	main.bus.set_physics_process(false)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 1000
	RenderingServer.render_loop_enabled = false
	print("GPU ", RenderingServer.get_video_adapter_name(), " ", root.size)
	for s in [1830, 2400, 3770, 4750, 5470, 7130, 8700, 10050, 10600, 11250, 12180, 12900, 14100, 16200]:
		var centre: Vector3 = main.curve.sample_baked(s)
		var ahead: Vector3 = main.curve.sample_baked(s + 15)
		ahead.y = centre.y
		main.bus.look_at_from_position(centre, ahead)
		main.offset_now = s
		main.camera_heading = main.bus.forward()
		main.camera_y = centre.y + main.CAMERA_HEIGHT
		main._move_camera(1.0)
		main._update_hud()
		await process_frame
		for i in 40:
			RenderingServer.force_draw(false, 1.0 / 60.0)
		var times := []

		for i in 9:
			var start := Time.get_ticks_usec()
			for frame in 10:
				RenderingServer.force_draw(false, 1.0 / 60.0)
			times.append(Time.get_ticks_usec() - start)
		times.sort()
		print("COST ", s, " ", times[4] * 0.0001, " ", times[8] * 0.0001, " ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		RenderingServer.force_draw(true, 1.0 / 60.0)
		root.get_texture().get_image().save_png(dir.path_join(str(s) + ".png"))
	quit()
