extends Control
## The wake lives in 3D, behind the bus and any intervening scenery.
## Short bursts and speed lines occupy the canvas behind the instruments.
const Icon := preload("res://hud/hud_icon.gd")
const Style := preload("res://hud/hud_style.gd")
const LIFE := 0.34
const ICE := Color("5eeeff")
var game: Node
var wake := ImmediateMesh.new()
var history := []
var lamp := OmniLight3D.new()
var pulse := 0.0
var kind := ""
var rush := 0.0
var time := 0.0
var tint := ICE


func setup(main: Node) -> void:
	game = main
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var trails := MeshInstance3D.new()
	trails.mesh = wake
	trails.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/vehicle_trail.gdshader")
	trails.material_override = material
	game.add_child(trails)
	lamp.omni_range = 6.0
	lamp.light_specular = 0.15
	lamp.visible = false
	game.add_child(lamp)


func burst(event: String) -> void:
	kind = event
	pulse = 1.0


func _process(dt: float) -> void:
	if game.state != game.State.PLAY or not is_visible_in_tree():
		if rush > 0.0 or pulse > 0.0 or not history.is_empty():
			wake.clear_surfaces()
			history.clear()
			lamp.visible = false
			rush = 0.0
			pulse = 0.0
			queue_redraw()
		return
	time += dt
	var bus: Bus = game.bus
	var hot := bus.boost_left > 0.0
	var active := bus.airborne or hot or bus.drifting
	var is_drawing := rush > 0.0 or pulse > 0.0
	pulse = maxf(0.0, pulse - dt * (1.45 if kind == "board" else 2.6))
	rush = move_toward(rush, 1.0 if hot or bus.airborne else 0.0, dt * 6.0)
	if active:
		tint = ICE if bus.airborne else Color("39cbff")
		if bus.drifting:
			tint = game.TURBO_COLOURS[maxi(1, Rules.turbo_level(bus.drift_time))]
		var body := bus.trailer if bus.trailer else bus.body
		var rear := float(bus.vehicle.hit_length) * 0.5 - (0.4 if bus.trailer else 0.0)
		var centre := body.to_global(Vector3(0, 0.47 if bus.drifting else 0.92, rear))
		var axle := body.global_basis.x * float(bus.vehicle.width) * 0.43
		if not history.is_empty() and centre.distance_to(history.back()[1]) > 5:
			history.clear() # Recovery or a cut to a different vehicle.
		# Keep draw cost bounded on uncapped displays.
		if history.size() > 1 and time - history[-2][0] < 1.0 / 90.0:
			history.pop_back()
		history.append([time, centre, axle, tint.srgb_to_linear(), 0.51 if bus.drifting else 0.82])
		lamp.global_position = centre + body.global_basis.z * 0.74
		lamp.light_color = tint
		lamp.light_energy = 5.2 + sin(time * 42.0) * 0.7
	lamp.visible = active
	if not history.is_empty():
		while not history.is_empty() and time - history.front()[0] > LIFE:
			history.pop_front()
		_trails()
	if is_drawing or rush > 0.0:
		queue_redraw()


func _trails() -> void:
	wake.clear_surfaces()
	if history.size() < 2:
		return
	for side in [-1.0, 1.0]:
		wake.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for sample in history:
			var age: float = time - sample[0]
			var fade := 1.0 - smoothstep(0.0, LIFE, age)
			var axle: Vector3 = sample[2]
			var centre: Vector3 = sample[1] + axle * side * (1.0 + age * 3.0)
			var width: Vector3 = axle.normalized() * sample[4] * fade
			wake.surface_set_color(Color(sample[3], fade * fade))
			wake.surface_set_uv(Vector2(-1, age))
			wake.surface_add_vertex(centre - width)
			wake.surface_set_uv(Vector2(1, age))
			wake.surface_add_vertex(centre + width)
		wake.surface_end()


func _draw() -> void:
	if rush > 0.0:
		# Vanishing point stays open for the next pickup and steering cues.
		for i in 54:
			var ray := Vector2.from_angle(i * 2.4)
			var phase := fposmod(time * (1.7 + 0.3 * (i % 5)) + i * 0.397, 1.0)
			var root := size * (Vector2(0.5, 0.45) + ray * (0.30 + phase * 0.32))
			var width := ray.orthogonal() * (1.4 + i % 4)
			var end := root + size * ray * (0.09 + 0.018 * (i % 5))
			draw_colored_polygon(PackedVector2Array([root, end + width, end - width]),
				Color(tint.lightened(0.46), rush * 0.53 * sin(phase * PI)))
	# A subpixel star is degenerate once projected onto a large canvas.
	if pulse < 0.025:
		return
	var centre: Vector2 = game.camera.unproject_position(game.bus.global_position + Vector3.UP * 1.52)
	var t := 1.0 - pulse
	var r := 92 + (1.0 - pow(pulse, 3)) * 227.0
	var board := kind == "board"
	var colour := Style.GOLD if board else (ICE if kind == "land" else Color("ff573d"))
	var squash := Vector2(1.45, 0.42) if kind == "land" else Vector2(1.0, 0.9)
	if kind == "land":
		centre.y += 142
	for i in 21:
		var ray := Vector2.from_angle(i * TAU / 21.0 + t * 0.25)
		var pos := centre + ray * squash * r * (1.0 + 0.33 * sin(i * 13.0))
		if board:
			pos.y -= t * 195.0
		var ink := Color(Style.SNOW if i % 3 == 0 else colour, minf(1.0, pulse * 1.8))
		if not board and i % 3 != 0:
			var across := ray.orthogonal() * pulse * 15
			var tail := pos + ray * squash * (55.0 + pulse * 123.0)
			draw_colored_polygon(PackedVector2Array([pos, tail + across, tail - across]), ink)
		else:
			var extent := Vector2.ONE * (32.0 + 39.0 * (i % 2)) * sqrt(pulse)
			draw_set_transform(pos)
			Icon.paint(self, "star", Rect2(-extent * 0.5, extent), ink)
			draw_set_transform(Vector2.ZERO)
