extends SceneTree
## Headless endurance test. Only this instance gets extra time to reach the terminus.
## godot --headless --path game --fixed-fps 60 --script ../tools/drive_city.gd -- --autopilot --nonstop

func _initialize() -> void:
	assert(OS.get_cmdline_user_args().has("--autopilot"))
	var main: Node = load("res://main.tscn").instantiate()
	main.save_path = "user://city_test.json"
	root.add_child(main)
	await physics_frame
	main.rules.time_left = 650
	var last := 0.0
	var stuck := 0
	while not main.report["finished"]:
		await physics_frame
		if main.offset_now > last + 1.0:
			last = main.offset_now
			stuck = 0
		else:
			stuck += 1
			if stuck > 600:
				push_error("Stuck at %f m" % last)
				quit(1)
				return
