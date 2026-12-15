extends SceneTree
## Revisit Vegbilder cameras using the game's lighting and imported map.
## Run with a local survey index and an output directory, both absolute paths.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var survey: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var folder: String = args[1]
	DirAccess.make_dir_recursive_absolute(folder)
	RenderingServer.render_loop_enabled = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var game: Node = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("street_%d.json" % OS.get_process_id())
	root.add_child(game)
	await process_frame
	game._on_name_submitted("M1")
	game._confirm_vehicle()
	game.state = game.State.PLAY
	game.set_physics_process(false)
	game.bus.set_physics_process(false)
	game.bus.hide()
	for layer in game.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	for child in game.camera.get_children():
		if child is GPUParticles3D:
			child.emitting = false
	game.camera.fov = 57.0
	await physics_frame
	for p in survey.photos:
		var file := folder.path_join(p.id + ".jpg")
		if FileAccess.file_exists(file):
			continue
		var s: float = p.m * game._route_scale()
		game.offset_now = s
		var at: Vector3 = game.curve.sample_baked(s)
		var heading := deg_to_rad(p.heading)
		var slope: float = (game.curve.sample_baked(s + 5).y - game.curve.sample_baked(maxf(0, s - 5)).y) / 10.0
		var dir := Vector3(sin(heading), 0, -cos(heading))
		if dir.dot(game.curve.sample_baked(s + 5) - game.curve.sample_baked(maxf(0, s - 5))) < 0:
			slope = -slope
		game.bus.position = at
		# WFS provides heading and plan coordinates. Lens, height and pitch are estimates.
		var eye := Vector3(p.east, at.y + 2.45, -p.north)
		game.camera.look_at_from_position(eye, eye + dir + Vector3.UP * (slope - 0.1))
		game.tube_camera = float(game._in_tunnel())
		if game.sky_fx.env:
			game.sky_fx._blend_tunnel(1.0)
		await process_frame
		RenderingServer.force_draw(false, 1.0 / 60.0)
		if root.get_texture().get_image().save_jpg(file, 0.94) != OK:
			quit(1)
			return
	game.audio.shutdown()
	game.queue_free()
	await process_frame
	quit()
