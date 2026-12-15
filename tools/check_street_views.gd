extends SceneTree
## The winter scene has no collision in the game. Give it a temporary test
## layer to check sight lines from the moving chase camera to the bus.
const WINTER := 1 << 24


func _initialize() -> void:
	var game: Node = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("street_check_%d.json" % OS.get_process_id())
	root.add_child(game)
	await physics_frame
	game.set_physics_process(false)
	game.bus.set_physics_process(false)
	var winter := game.find_child("Winter", true, false)
	assert(winter != null)
	for mesh in winter.find_children("*", "MeshInstance3D", true, false):
		var body := StaticBody3D.new()
		body.collision_layer = WINTER
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		shape.shape = mesh.mesh.create_trimesh_shape()
		body.add_child(shape)
		mesh.add_child(body)
	await physics_frame
	await physics_frame
	var space := root.get_world_3d().direct_space_state
	var count := 0
	var blocked := 0
	var nearest := INF
	for s in range(1, int(game.curve.get_baked_length()) - 5, 2):
		game.offset_now = s
		var p: Vector3 = game.curve.sample_baked(s)
		var dir: Vector3 = game.curve.sample_baked(s + 5) - p
		dir.y = 0
		dir = dir.normalized()
		for lane in [-2.8, 0.0, 2.8]:
			var at: Vector3 = p + dir.cross(Vector3.UP) * lane
			game.bus.look_at_from_position(at, at + dir)
			game.camera_heading = dir
			game.bus.speed = 42
			game.tube_camera = float(game._in_tunnel())
			game._move_camera(1.0)
			var eye: Vector3 = game.camera.position
			var focus := at + Vector3.UP * 1.8
			if eye.distance_to(focus) < 3.5:
				print("close camera ", s, " lane ", lane, " distance ", eye.distance_to(focus), " focus ", focus)
				var block := space.intersect_ray(
					PhysicsRayQueryParameters3D.create(
						focus, focus - dir * 12 + Vector3.UP * 3.4, 15, [game.bus.get_rid()]
					)
				)
				if block:
					print(block.collider.get_path(), block.position)
			nearest = minf(nearest, eye.distance_to(focus))
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, focus, WINTER))
			count += 1
			if not hit.is_empty():
				if blocked < 20:
					print("winter obstruction at ", s, " lane ", lane, " point ", hit.position)
				blocked += 1
	print("Chase rays ", count, ", winter obstructions ", blocked, ", closest camera ", snappedf(nearest, 0.01))
	game.audio.shutdown()
	game.queue_free()
	await process_frame
	quit(1 if blocked or nearest < 3.5 else 0)
