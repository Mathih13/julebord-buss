extends SceneTree
## Audit road clearance headless, or add -- --frames=/tmp/course for a chase camera tour.
var game: Node


func _initialize() -> void:
	game = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("course_views_%d.json" % OS.get_process_id())
	root.add_child(game)
	await physics_frame
	await physics_frame
	game.set_physics_process(false)
	game.bus.set_physics_process(false)
	game._start_round("Juleruta")
	game.state = game.State.PLAY
	var errors := 0
	for item in game.items:
		var pos: Vector3 = item.pos
		var floor_y: float = game.bus._surface(pos, pos.y, -INF, true)
		# Check the swept volume, not just the centre. Include both ends of
		# the nisse patrol, the sled slide, the ramp and any overhead wall.
		var box := BoxShape3D.new()
		box.size = {"ramp": Vector3(4.2, 2.0, 9), "car": Vector3(2, 2, 4.5),
			"nisse": Vector3(2.8, 3, 1), "sled": Vector3(4.4, 3.8, 1.3),
			"air_clock": Vector3(2.5, 6.2, 2.5), "snow": Vector3(6.9, 2.0, 6.9)
		}.get(item.kind, Vector3(2.5, 3, 2.5))
		var centre := pos + Vector3.UP * (0.2 + box.size.y * 0.5)
		if item.kind == "sled":
			centre -= item.side * signf(item.lane) * 0.72
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = box
		query.transform = Transform3D(Basis(Vector3.UP, item.yaw), centre)
		query.collision_mask = 1
		query.exclude = [game.bus.get_rid()]
		var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
		var wall := space.intersect_shape(query, 1)
		if item.kind == "ramp":
			# A boosted articulated bus can fly about 88 m and rise 7 m.
			box.size = Vector3(3, 10, 5)
			query.collision_mask |= Bus.DECK_LAYER | Bus.ROAD_LAYER
			for step in range(0, 96, 4):
				var mid: Vector3 = game.curve.sample_baked(item.along + step) + item.side * item.lane
				query.transform = Transform3D(Basis(Vector3.UP, item.yaw), mid + Vector3.UP * 6)
				wall.append_array(space.intersect_shape(query, 1))
		if not game.bus.on_road or absf(pos.y - floor_y) > 0.35 or wall:
			print("Check ", item.kind, " @ ", item.along, " road ", game.bus.on_road, " height ", pos.y - floor_y, " wall ", wall)
			errors += 1
	print("Checked ", game.items.size(), " positions, ", errors, " issues")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			await tour(arg.trim_prefix("--frames="))
	game.audio.shutdown()
	game.queue_free()
	await create_timer(.12).timeout
	quit(int(errors > 0))


func tour(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var seen := {}
	for item in game.items:
		var kind: String = item.kind
		if kind == "air_clock":
			continue
		if game.items.any(func(other): return item.along == other.along and item.kind != other.kind):
			kind = "fork"
		if kind in seen:
			continue
		seen[kind] = true
		for gap in [86, 26]:
			game.bus.settle()
			game.bus.speed = 42
			game.offset_now = item.along - gap
			var at: Vector3 = game.curve.sample_baked(game.offset_now)
			var aim: Vector3 = game.curve.sample_baked(game.offset_now + 12)
			aim.y = at.y
			game.bus.look_at_from_position(at, aim)
			game.camera_heading = game.bus.forward()
			game.tube_camera = float(game._in_tunnel())
			game._move_camera(1.0)
			game._move_traffic(0.0)
			game._check_items(0.0)
			game._update_hud()
			if game.sky_fx.env:
				game.sky_fx._blend_tunnel(1.0)
			for frame in 6:
				await process_frame
			root.get_texture().get_image().save_png(folder.path_join("%s_%d.png" % [kind, gap]))
