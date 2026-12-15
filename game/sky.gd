extends Node3D
## SKY module of Siste Buss: the night sky, the moon, ambient light, fog and post effects, snowfall,
## particles, garlands and street lamps. main.gd makes one of these in _build_world.
##
## Every number that decides the look is a constant here, so one balance pass can tune the frame.
## For a test run, switch parts off without an edit: `-- --sky-off=ssao,glow` (or `--sky-off=all`
## for the plain light of the old game), force parts on with `--sky-on=volumetric,ssr`, and try
## other numbers with `--sky-set=exposure=1.2,moon=0.7` (see _number for the names).

# ---- Switches. The costly ones first. ----
const SSAO := true  # Contact shade under buildings, trees and the bus.
const VOLUMETRIC_FOG := false  # Real light cones in the air. Costly: off by default.
const SSR := false  # Screen-space reflections of lit windows and lamps in the wet road. Costly.
const GLOW := true
const AURORA := true

# ---- Northern lights ----
const AURORA_ENERGY := 0.58
const AURORA_NORTH := Vector2(0.0, -1.0)  # Map direction (x, z) of the middle of the display. -Z is north.

# ---- Moon ----
const MOON_DIRECTION := Vector3(0.58, 0.50, 0.64)  # Towards the moon: low in the south-east, over the sea.
const MOON_COLOUR := Color(0.68, 0.79, 1.0)
const MOON_ENERGY := 0.85
const MOON_SHADOW_DISTANCE := 260.0

# ---- Ambient light, exposure and tone ----
const AMBIENT_COLOUR := Color(0.29, 0.39, 0.70)
const AMBIENT_ENERGY := 0.9
const AMBIENT_SKY_SHARE := 0.5  # The rest is the flat colour above.
const EXPOSURE := 1.0
const TONEMAP_WHITE := 6.0

# ---- Contact shade (SSAO) ----
const SSAO_RADIUS := 2.2
const SSAO_INTENSITY := 3.2
const SSAO_LIGHT_AFFECT := 0.35  # 0: only ambient light is shaded. 1: lamp and moon light too.

# ---- Glow ----
const GLOW_INTENSITY := 0.55
const GLOW_BLOOM := 0.03
const GLOW_THRESHOLD := 1.0

# ---- Haze ----
const FOG_COLOUR := Color(0.18, 0.26, 0.53)
const FOG_DENSITY := 0.0015
const FOG_SKY_BLEND := 0.38  # How much the haze takes the colour of the sky behind it.
const FOG_MOON_SCATTER := 0.12
const VOLUMETRIC_DENSITY := 0.004  # Only with VOLUMETRIC_FOG.

# ---- Street lamps ----
const LAMPS := true
const LAMP_SPACING := 40.0  # Lamps stand at route offsets that are multiples of 40 m.
const CENTRE_FROM := 4200.0  # Kvadraturen: lanterns in place of masts, and the festive garlands.
const CENTRE_TO := 5300.0
const LAMP_COLOUR := Color(1.0, 0.67, 0.39)  # Warm white masts.
const LANTERN_COLOUR := Color(1.0, 0.64, 0.34)  # Amber lanterns in the centre.
const LAMP_LIGHT_ENERGY := 10.0
const LAMP_LIGHT_RANGE := 20.0
const LANTERN_LIGHT_ENERGY := 6.0
const LANTERN_LIGHT_RANGE := 14.0
const LAMP_LIGHT_FADE_FROM := 170.0  # Real lights fade out between here ...
const LAMP_LIGHT_FADE_LENGTH := 80.0  # ... and here. Past that only the glow dots and ground discs draw.
const LAMP_LENS_ENERGY := 6.0
const LAMP_HALO_RADIUS := 1.5
const LAMP_HALO_ENERGY := 0.65
const LAMP_POOL_RADIUS := 12.0
const LAMP_POOL_ENERGY := 0.5

# ---- Snowfall ----
const SNOW := true
const SNOW_FLAKES := 10000  # In one block of air of SNOW_BOX metres, which repeats around the camera.
const SNOW_BOX := Vector3(56.0, 34.0, 56.0)
const SNOW_FALL := Vector3(0.9, -2.3, 0.5)  # Wind and fall speed, m/s.
const SNOW_SIZE := 0.034  # Radius of a middle-sized flake, metres.
const SNOW_OPACITY := 1.0
const SNOW_GLOW_FLOOR := 0.32  # Light of a flake in full darkness.
const SNOW_CATCH_LIGHT := 0.55  # Share of headlight and lamp light a flake throws back.
const SNOW_SHUTTER := 0.010  # Seconds of streak at speed.

# ---- Confetti and drift sparks ----
const CONFETTI_COLOURS := [Color("ff3b4e"), Color("ffd23f"), Color("35c46f"), Color("ffffff"), Color("3fa9ff"), Color("ff7ad9")]
const SPARK_GLOW := 4.0  # Emission of a spark, in its turbo colour.

# ---- Garlands ----
const GARLANDS := true
const GARLAND_HEIGHT := 7.1  # Where a string meets the masts.
const GARLAND_SAG := 0.065  # Share of the span.
const GARLAND_BULB_SPACING := 0.62
const GARLAND_BULB_RADIUS := 0.21
const GARLAND_ENERGY := 1.5
const GARLAND_TWINKLE := 0.3
const GARLAND_WARM := Color(1.0, 0.72, 0.38)
const GARLAND_COLOURS := [Color(1.0, 0.15, 0.10), Color(1.0, 0.70, 0.16), Color(0.16, 1.0, 0.30), Color(0.20, 0.46, 1.0)]
const FESTIVE_HEIGHT := 8.4  # Where a centre garland meets the facades, when the buildings are tall enough.
const FESTIVE_MIN_ROOF := 7.0
const STAR_RADIUS := 0.85
const STAR_COLOUR := Color(1.0, 0.78, 0.34)

# ---- Tunnels ----
const TUNNEL_LIGHT_SPACING := 20.0
const TUNNEL_ROOF := 7.0
const TUNNEL_LIGHT_ENERGY := 9.0
const TUNNEL_LIGHT_RANGE := 19.0
const TUNNEL_COLOURS := [Color(1.0, 0.61, 0.44), Color(0.5, 0.77, 1.0), Color(0.59, 1.0, 0.82)]  # Sodium, ice, warm.
const TUNNEL_STRINGS := 2  # Index of the tunnel with strings of coloured bulbs along the walls. -1: none.
const TUNNEL_AMBIENT := 0.10  # Light between the fixtures, as a share of the fixture colour.
const TUNNEL_FOG_DENSITY := 0.0035
const TUNNEL_FADE_OUTSIDE := 25.0  # Metres before the portal where the night starts to fade ...
const TUNNEL_FADE_INSIDE := 60.0  # ... and metres inside where it is gone.

var main: Node3D
var env: Environment
var roadside := {}  # game/data/sky_roadside.json, made by tools/sky_roadside.gd.
var tunnel_blend := 0.0  # 0 under the sky, 1 deep in a tunnel.
var tunnel_colour := Color.WHITE
var snow_material: ShaderMaterial
var _last_eye := Vector3.ZERO
var _eye_velocity := Vector3.ZERO
var moon: DirectionalLight3D
var sky_material: ShaderMaterial
var _off := {}
var _forced := {}
var _numbers := {}


func setup(game: Node3D) -> void:
	main = game
	for arg in OS.get_cmdline_user_args():
		if arg == "--quality=high":
			_forced["volumetric"] = true
			_forced["ssr"] = true
		if arg == "--quality=low":
			_off["ssao"] = true
			_numbers["msaa"] = 0
		if arg.begins_with("--sky-off="):
			for part in arg.trim_prefix("--sky-off=").split(","):
				_off[part] = true
		if arg.begins_with("--sky-on="):
			for part in arg.trim_prefix("--sky-on=").split(","):
				_forced[part] = true
		if arg.begins_with("--sky-set="):
			for part in arg.trim_prefix("--sky-set=").split(","):
				_numbers[part.get_slice("=", 0)] = float(part.get_slice("=", 1))
	if _off.has("all"):
		_build_plain_light()
	else:
		_build_light()


## Anti-aliasing and shadow quality are in the [rendering] part of project.godot.
## A test run can change the anti-aliasing: `--sky-set=msaa=0,screen_aa=0`. `--sky-off=all` turns both off.
func _ready() -> void:
	var view := get_viewport()
	if _off.has("all"):
		view.msaa_3d = Viewport.MSAA_DISABLED
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	if _numbers.has("msaa"):
		view.msaa_3d = int(_numbers["msaa"]) as Viewport.MSAA
	if _numbers.has("screen_aa"):
		view.screen_space_aa = int(_numbers["screen_aa"]) as Viewport.ScreenSpaceAA


func _on(part: String, switch: bool) -> bool:
	if _off.has("all") or _off.has(part):
		return false
	return switch or _forced.has(part)


## A constant, or the value from `--sky-set=<name>=<value>` in a test run.
func _number(setting: String, value: float) -> float:
	return _numbers.get(setting, value)


## The light of the game before the graphics pass. Only for cost comparisons (`--sky-off=all`).
func _build_plain_light() -> void:
	moon = DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-50, -35, 0)
	moon.light_color = Color("a9c0ff")
	moon.light_energy = 0.45
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 200.0
	add_child(moon)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.sky.sky_material.sky_top_color = Color("0f1c3f")
	env.sky.sky_material.sky_horizon_color = Color("e08a63")
	env.sky.sky_material.ground_horizon_color = Color("3b4a70")
	env.sky.sky_material.ground_bottom_color = Color("10182c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("7f93c4")
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color("56658f")
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.15
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)


func _build_light() -> void:
	moon = DirectionalLight3D.new()
	moon.light_color = MOON_COLOUR
	moon.light_energy = _number("moon", MOON_ENERGY)
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.directional_shadow_max_distance = MOON_SHADOW_DISTANCE
	moon.directional_shadow_blend_splits = true
	moon.shadow_blur = 1.5
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(moon)
	moon.look_at_from_position(Vector3.ZERO, -MOON_DIRECTION, Vector3.UP)  # A light shines along its -Z.

	sky_material = ShaderMaterial.new()
	sky_material.shader = load("res://shaders/sky_night.gdshader")
	sky_material.set_shader_parameter("moon_direction", MOON_DIRECTION.normalized())

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky_material
	env.sky.process_mode = Sky.PROCESS_MODE_QUALITY  # The sky never changes, so it is filtered once.
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = AMBIENT_COLOUR
	env.ambient_light_sky_contribution = AMBIENT_SKY_SHARE
	env.ambient_light_energy = _number("ambient", AMBIENT_ENERGY)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = int(_number("tonemap", Environment.TONE_MAPPER_FILMIC)) as Environment.ToneMapper
	env.tonemap_exposure = _number("exposure", EXPOSURE)
	env.tonemap_white = _number("white", TONEMAP_WHITE)

	env.glow_enabled = _on("glow", GLOW)
	env.glow_intensity = _number("glow", GLOW_INTENSITY)
	env.glow_bloom = _number("bloom", GLOW_BLOOM)
	env.glow_hdr_threshold = _number("glow_threshold", GLOW_THRESHOLD)
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN

	env.fog_enabled = true
	env.fog_light_color = FOG_COLOUR
	env.fog_density = _number("fog", FOG_DENSITY)
	env.fog_aerial_perspective = FOG_SKY_BLEND
	env.fog_sun_scatter = FOG_MOON_SCATTER
	env.fog_sky_affect = 0.0

	env.ssao_enabled = _on("ssao", SSAO)
	env.ssao_radius = _number("ssao_radius", SSAO_RADIUS)
	env.ssao_intensity = _number("ssao_intensity", SSAO_INTENSITY)
	env.ssao_light_affect = _number("ssao_light", SSAO_LIGHT_AFFECT)
	if _on("volumetric", VOLUMETRIC_FOG):
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = _number("volumetric", VOLUMETRIC_DENSITY)
		env.volumetric_fog_albedo = Color(0.8, 0.88, 1.0)
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = 96.0
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
		env.volumetric_fog_temporal_reprojection_amount = 0.8
	if _on("ssr", SSR):
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.ssr_fade_in = 0.2
		env.ssr_fade_out = 2.5
		env.ssr_depth_tolerance = 0.5

	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	if _on("aurora", AURORA):
		_build_aurora()


## A band of sky over the northern horizon, as a mesh of view directions. See shaders/sky_aurora.gdshader.
func _build_aurora() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := 28
	var rows := 8
	var middle := atan2(AURORA_NORTH.y, AURORA_NORTH.x)
	var grid := []
	for r in rows + 1:
		var up := deg_to_rad(lerpf(1.0, 62.0, float(r) / rows))
		for c in columns + 1:
			var around := middle + deg_to_rad(lerpf(-80.0, 80.0, float(c) / columns))
			grid.append(Vector3(cos(around) * cos(up), sin(up), sin(around) * cos(up)))
	for r in rows:
		for c in columns:
			var i := r * (columns + 1) + c
			for corner in [i, i + columns + 1, i + columns + 2, i, i + columns + 2, i + 1]:
				tool.add_vertex(grid[corner])
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/sky_aurora.gdshader")
	material.set_shader_parameter("energy", AURORA_ENERGY)
	material.set_shader_parameter("north", AURORA_NORTH)
	material.render_priority = -100  # Before the snow and the lamp glow.
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = material
	node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_to_group("sky_aurora")
	add_child(node)


## Falling snow around the camera. main.gd hangs the result on the camera, but the flakes live in
## world space: see shaders/sky_snow.gdshader.
func snowfall() -> Node3D:
	var holder := Node3D.new()
	if not _on("snow", SNOW):
		return holder
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	many.mesh = quad
	many.instance_count = SNOW_FLAKES
	var dice := RandomNumberGenerator.new()
	dice.seed = 2412  # Fixed, so screenshots repeat.
	for i in SNOW_FLAKES:
		var home := Vector3(dice.randf() * SNOW_BOX.x, dice.randf() * SNOW_BOX.y, dice.randf() * SNOW_BOX.z)
		many.set_instance_transform(i, Transform3D(Basis(), home))
		many.set_instance_custom_data(i, Color(dice.randf(), dice.randf(), dice.randf(), dice.randf()))
	snow_material = ShaderMaterial.new()
	snow_material.shader = load("res://shaders/sky_snow.gdshader")
	snow_material.set_shader_parameter("box", SNOW_BOX)
	snow_material.set_shader_parameter("fall", SNOW_FALL)
	snow_material.set_shader_parameter("size", SNOW_SIZE)
	snow_material.set_shader_parameter("opacity", SNOW_OPACITY)
	snow_material.set_shader_parameter("glow_floor", SNOW_GLOW_FLOOR)
	snow_material.set_shader_parameter("catch_light", SNOW_CATCH_LIGHT)
	snow_material.set_shader_parameter("shutter", SNOW_SHUTTER)
	var node := MultiMeshInstance3D.new()
	node.top_level = true  # The shader places the flakes. The node stays at the world origin.
	node.multimesh = many
	node.material_override = snow_material
	node.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_to_group("sky_snow")
	holder.add_child(node)
	return holder


## Confetti (burst > 0) and drift sparks (burst = 0). main.gd sets the spark colour by turbo level
## through `draw_pass_1.material.albedo_color`, so that stays a StandardMaterial3D on a primitive mesh.
func particles(amount: int, life: float, burst: float) -> GPUParticles3D:
	var node := GPUParticles3D.new()
	node.amount = amount
	node.lifetime = life
	node.explosiveness = burst
	node.local_coords = false
	node.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 60, 80))
	var motion := ParticleProcessMaterial.new()
	node.process_material = motion
	var colours := Gradient.new()
	if burst > 0.0:
		# Paper: thrown up hard, stopped by the air, then it tumbles down.
		motion.direction = Vector3.UP
		motion.spread = 55.0
		motion.initial_velocity_min = 9.0
		motion.initial_velocity_max = 21.0
		motion.gravity = Vector3(0, -7.5, 0)
		motion.damping_min = 3.0
		motion.damping_max = 5.5
		motion.angle_min = 0.0
		motion.angle_max = 360.0
		motion.angular_velocity_min = -420.0
		motion.angular_velocity_max = 420.0
		motion.scale_min = 0.7
		motion.scale_max = 1.35
		motion.anim_speed_min = 3.0
		motion.anim_speed_max = 7.0
		motion.anim_offset_min = 0.0
		motion.anim_offset_max = 1.0
		var offsets := PackedFloat32Array()
		for i in CONFETTI_COLOURS.size():
			offsets.append(float(i) / CONFETTI_COLOURS.size())
		colours.colors = PackedColorArray(CONFETTI_COLOURS)
		colours.offsets = offsets
		colours.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT  # Clean paper colours, no mixes.
		var ramp := GradientTexture1D.new()
		ramp.gradient = colours
		motion.color_initial_ramp = ramp
		var fade := Gradient.new()
		fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
		fade.offsets = PackedFloat32Array([0.0, 0.8, 1.0])
		var fade_ramp := GradientTexture1D.new()
		fade_ramp.gradient = fade
		motion.color_ramp = fade_ramp
		var paper := QuadMesh.new()
		paper.size = Vector2(0.34, 0.34)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		material.billboard_keep_scale = true
		material.vertex_color_use_as_albedo = true
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_texture = _confetti_texture()
		material.particles_anim_h_frames = 8
		material.particles_anim_v_frames = 1
		material.particles_anim_loop = true
		paper.material = material
		node.draw_pass_1 = paper
	else:
		# Sparks: thrown back and up from the rear axle, each one a short glowing needle along its path.
		motion.direction = Vector3(0.0, 0.55, 1.0)
		motion.spread = 32.0
		motion.initial_velocity_min = 5.0
		motion.initial_velocity_max = 14.0
		motion.gravity = Vector3(0, -17, 0)
		motion.particle_flag_align_y = true
		motion.scale_min = 0.6
		motion.scale_max = 1.5
		var shrink := Curve.new()
		shrink.add_point(Vector2(0.0, 1.0))
		shrink.add_point(Vector2(0.5, 0.8))
		shrink.add_point(Vector2(1.0, 0.0))
		var shrink_texture := CurveTexture.new()
		shrink_texture.curve = shrink
		motion.scale_curve = shrink_texture
		var needle := CylinderMesh.new()
		needle.top_radius = 0.045
		needle.bottom_radius = 0.0
		needle.height = 0.55
		needle.radial_segments = 4
		needle.rings = 1
		var material := StandardMaterial3D.new()
		material.albedo_color = Color.WHITE
		material.emission_enabled = true
		material.emission = Color.WHITE
		material.emission_energy_multiplier = SPARK_GLOW
		needle.material = material
		node.draw_pass_1 = needle
	return node


## Eight pictures of one piece of paper as it turns over. The particles play them in a loop.
func _confetti_texture() -> ImageTexture:
	var frames := 8
	var cell := 32
	var image := Image.create(cell * frames, cell, false, Image.FORMAT_RGBA8)
	for frame in frames:
		var turn := PI * frame / frames
		var tall := maxf(absf(cos(turn)), 0.1) * 0.30
		var shade := 0.72 + 0.28 * absf(cos(turn))
		for y in cell:
			for x in cell:
				var p := Vector2((x + 0.5) / cell - 0.5, (y + 0.5) / cell - 0.5)
				var inside := minf(0.46 - absf(p.x), tall - absf(p.y)) * cell  # Pixels inside the edge.
				image.set_pixel(frame * cell + x, y, Color(shade, shade, shade, clampf(inside + 0.5, 0.0, 1.0)))
	return ImageTexture.create_from_image(image)


## Garlands, street lamps and tunnel light. main.gd calls this once the route line exists.
func build_roadside() -> void:
	if _off.has("all"):
		_build_old_garlands()
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/sky_roadside.json"))
	if not data is Dictionary:
		push_error("sky.gd: could not read res://data/sky_roadside.json")
		return
	roadside = data
	if _on("lamps", LAMPS):
		_build_lamps()
		_build_tunnel_lights()
	if _on("garlands", GARLANDS):
		_build_garlands()


func _build_old_garlands() -> void:
	var curve: Curve3D = main.curve
	var spots := PackedVector3Array()
	var offset := 25.0
	while offset < curve.get_baked_length():
		if not in_tunnel(offset, 20.0):
			var centre := curve.sample_baked(offset)
			var side: Vector3 = main._right_of(offset)
			for i in range(-6, 7):
				var t := i / 6.0
				spots.append(centre + side * t * 9.0 + Vector3.UP * (7.2 - 1.3 * (1.0 - t * t)))
		offset += 60.0
	var bulbs := MultiMesh.new()
	bulbs.transform_format = MultiMesh.TRANSFORM_3D
	bulbs.mesh = SphereMesh.new()
	bulbs.mesh.radius = 0.11
	bulbs.mesh.height = 0.22
	bulbs.mesh.radial_segments = 6
	bulbs.mesh.rings = 3
	bulbs.instance_count = spots.size()
	for i in spots.size():
		bulbs.set_instance_transform(i, Transform3D(Basis(), spots[i]))
	var node := MultiMeshInstance3D.new()
	node.multimesh = bulbs
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ffcf7a")
	material.emission_enabled = true
	material.emission = Color("ffcf7a")
	material.emission_energy_multiplier = 4.0
	node.material_override = material
	add_child(node)


# ---------------------------------------------------------------------------------------------
# Street lamps
# ---------------------------------------------------------------------------------------------

## One lamp at every multiple of 40 m, on both sides where there is room. Posts are MultiMeshes in
## chunks along the route. Each lamp has a real light that fades out with distance, a glow dot that
## stays visible far away, and a flat disc of light on the ground for the far view.
func _build_lamps() -> void:
	var curve: Curve3D = main.curve
	var posts := {}  # [style, chunk] -> transforms
	var dots := []  # [position, radius, colour]
	var discs := []  # [position, colour]
	var heads := {"mast": Vector3(2.05, 8.02, 0.0), "lantern": Vector3(0.0, 3.85, 0.0), "bracket": Vector3(1.0, 4.2, 0.0)}
	var lights := Node3D.new()
	lights.name = "LampLights"
	add_child(lights)
	for row in roadside["rows"]:
		var offset: float = row[0]
		if fmod(offset + 0.5, LAMP_SPACING) > 1.0:
			continue
		var centre := curve.sample_baked(offset)
		for side in 2:
			var cell: Array = row[2 + side]
			var kind := int(cell[3])
			if kind == 0:
				continue
			var at := Vector3(cell[4], cell[5], cell[6])
			var to_road := centre - at
			to_road.y = 0.0
			if to_road.length() < 0.05:
				to_road = main._right_of(offset) * (1.0 if side == 0 else -1.0)
			to_road = to_road.normalized()
			var facing := Basis(to_road, Vector3.UP, to_road.cross(Vector3.UP))
			var festive := offset >= CENTRE_FROM and offset <= CENTRE_TO
			var style := "bracket" if kind == 3 else ("lantern" if festive and kind == 1 else "mast")
			var key := [style, int(offset / 800.0)]
			if not posts.has(key):
				posts[key] = []
			posts[key].append(Transform3D(facing, at))
			var colour := LAMP_COLOUR if style == "mast" else LANTERN_COLOUR
			var head: Vector3 = at + facing * heads[style]
			dots.append([head, LAMP_HALO_RADIUS if style == "mast" else LAMP_HALO_RADIUS * 0.8, colour])
			discs.append([Vector3(head.x, at.y, head.z), colour])
			var light := OmniLight3D.new()
			light.position = head - Vector3.UP * 0.4
			light.light_color = colour
			light.light_energy = LAMP_LIGHT_ENERGY if style == "mast" else LANTERN_LIGHT_ENERGY
			light.omni_range = LAMP_LIGHT_RANGE if style == "mast" else LANTERN_LIGHT_RANGE
			light.light_specular = 0.42
			light.shadow_enabled = false
			light.distance_fade_enabled = true
			light.distance_fade_begin = LAMP_LIGHT_FADE_FROM
			light.distance_fade_length = LAMP_LIGHT_FADE_LENGTH
			lights.add_child(light)
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/sky_lamp.gdshader")
	material.set_shader_parameter("glow_energy", LAMP_LENS_ENERGY)
	var meshes := {"mast": _mast_mesh(), "lantern": _lantern_mesh(false), "bracket": _lantern_mesh(true)}
	for key in posts:
		var node := _instances(meshes[key[0]], posts[key], material)
		node.visibility_range_end = 900.0
	_glow_dots(dots, LAMP_HALO_ENERGY)

	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE
	var places := []
	var colours := []
	for entry in discs:
		places.append(Transform3D(Basis().scaled(Vector3.ONE * LAMP_POOL_RADIUS * 2.0), entry[0]))
		colours.append(entry[1])
	var pool := ShaderMaterial.new()
	pool.shader = load("res://shaders/sky_pool.gdshader")
	pool.set_shader_parameter("energy", LAMP_POOL_ENERGY)
	pool.set_shader_parameter("fade_from", LAMP_LIGHT_FADE_FROM)
	pool.set_shader_parameter("fade_to", LAMP_LIGHT_FADE_FROM + LAMP_LIGHT_FADE_LENGTH)
	pool.set_shader_parameter("haze", FOG_DENSITY)
	_instances(disc, places, pool, colours)


## Fixtures along the roof of each tunnel, with a real light every TUNNEL_LIGHT_SPACING metres.
func _build_tunnel_lights() -> void:
	var curve: Curve3D = main.curve
	var to_curve: float = main._route_scale()
	var places := []
	var colours := []
	var dots := []
	var strings := []
	var lights := Node3D.new()
	lights.name = "TunnelLights"
	add_child(lights)
	for index in main.route["tunnels"].size():
		var tunnel: Array = main.route["tunnels"][index]
		var colour: Color = TUNNEL_COLOURS[index % TUNNEL_COLOURS.size()]
		var offset: float = tunnel[0] * to_curve + 8.0
		while offset < tunnel[1] * to_curve - 4.0:
			var centre := curve.sample_baked(offset)
			var right: Vector3 = main._right_of(offset)
			var along := right.cross(Vector3.UP)
			for lane in [-4.4, 4.4]:
				var at: Vector3 = centre + right * lane + Vector3.UP * (TUNNEL_ROOF - 0.22)
				places.append(Transform3D(Basis(right, Vector3.UP, -along), at))
				colours.append(colour)
				dots.append([at - Vector3.UP * 0.15, 1.0, colour])
			var light := OmniLight3D.new()
			light.position = centre + Vector3.UP * (TUNNEL_ROOF - 1.3)
			light.light_color = colour
			light.light_energy = TUNNEL_LIGHT_ENERGY
			light.omni_range = TUNNEL_LIGHT_RANGE
			light.light_specular = 1.0
			light.shadow_enabled = false
			light.distance_fade_enabled = true
			light.distance_fade_begin = LAMP_LIGHT_FADE_FROM
			light.distance_fade_length = LAMP_LIGHT_FADE_LENGTH
			lights.add_child(light)
			offset += TUNNEL_LIGHT_SPACING
		if index == TUNNEL_STRINGS:
			# The last tunnel is dressed for Christmas: bulbs along both walls, hung from a hook every 12 m.
			var bulb := 0
			offset = tunnel[0] * to_curve + 5.0
			while offset < tunnel[1] * to_curve - 5.0:
				var centre := curve.sample_baked(offset)
				var right: Vector3 = main._right_of(offset)
				var height := 5.3 - 0.55 * absf(sin(offset * PI / 12.0))
				for wall in [-8.3, 8.3]:
					strings.append([centre + right * wall + Vector3.UP * height, GARLAND_BULB_RADIUS, GARLAND_COLOURS[bulb % GARLAND_COLOURS.size()]])
				bulb += 1
				offset += 1.1
	if not strings.is_empty():
		_glow_dots(strings, GARLAND_ENERGY, 1.6, GARLAND_TWINKLE)
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/sky_lamp.gdshader")
	material.set_shader_parameter("glow_energy", LAMP_LENS_ENERGY)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(tool, Vector3(0.0, 0.04, 0.0), Vector3(0.62, 0.16, 2.8), Color(0.35, 0.35, 0.36), Vector2(0.0, 0.6))
	_box(tool, Vector3(0.0, -0.06, 0.0), Vector3(0.46, 0.05, 2.5), Color(1.0, 1.0, 1.0), Vector2(1.0, 0.0))
	_instances(tool.commit(), places, material, colours)
	_glow_dots(dots, LAMP_HALO_ENERGY)


# ---------------------------------------------------------------------------------------------
# Garlands
# ---------------------------------------------------------------------------------------------

## Strings of lights across the road. Outside the centre a string hangs between two lamp masts.
## In the centre (Kvadraturen) a spruce garland with a lit star hangs between the facades, like
## the Christmas street of Markens gate. None in tunnels and none at stops, where no mast stands.
func _build_garlands() -> void:
	var curve: Curve3D = main.curve
	var wires := {}  # chunk -> SurfaceTool
	var dots := {}  # chunk -> [position, radius, colour] rows
	var count := 0
	for row in roadside["rows"]:
		var offset: float = row[0]
		if row[1] == 1:
			continue
		var left: Array = row[2]
		var right: Array = row[3]
		var centre := curve.sample_baked(offset)
		var side: Vector3 = main._right_of(offset)
		var festive := offset >= CENTRE_FROM and offset <= CENTRE_TO
		var from := Vector3.ZERO
		var to := Vector3.ZERO
		if festive:
			if left[1] <= 0.0 or right[1] <= 0.0 or left[1] + right[1] > 34.0 or left[2] < FESTIVE_MIN_ROOF or right[2] < FESTIVE_MIN_ROOF:
				continue
			from = centre - side * left[1] + Vector3.UP * minf(left[2] - 0.4, FESTIVE_HEIGHT)
			to = centre + side * right[1] + Vector3.UP * minf(right[2] - 0.4, FESTIVE_HEIGHT)
		else:
			if fmod(offset + 0.5, LAMP_SPACING) > 1.0 or not (int(left[3]) in [1, 2]) or not (int(right[3]) in [1, 2]):
				continue
			from = Vector3(left[4], left[5] + GARLAND_HEIGHT, left[6])
			to = Vector3(right[4], right[5] + GARLAND_HEIGHT, right[6])
		var chunk := int(offset / 800.0)
		if not wires.has(chunk):
			wires[chunk] = SurfaceTool.new()
			wires[chunk].begin(Mesh.PRIMITIVE_TRIANGLES)
			dots[chunk] = []
		var span := from.distance_to(to)
		var sag := minf(span * GARLAND_SAG, 1.3)
		var across := (to - from).cross(Vector3.UP).normalized()  # Along the road.
		var line := []
		var steps := 14
		for i in steps + 1:
			var t := float(i) / steps
			line.append(from.lerp(to, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t))
		var thin := []
		thin.resize(line.size())
		if festive:
			thin.fill(0.15)
			_tube(wires[chunk], line, thin, 6, Color(0.05, 0.17, 0.09), Vector2.ZERO, false, across)
			var snow_line := []
			for p in line:
				snow_line.append(p + Vector3.UP * 0.09)
			thin.fill(0.10)
			_tube(wires[chunk], snow_line, thin, 5, PAINT_SNOW, Vector2.ZERO, false, across)
			var bulbs := int(span / 0.42)
			for i in bulbs:
				var t := (i + 0.5) / bulbs
				var at := from.lerp(to, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
				at += across * (0.16 if i % 2 == 0 else -0.16) + Vector3.UP * (0.05 if i % 3 == 0 else -0.1)
				dots[chunk].append([at, GARLAND_BULB_RADIUS * 0.8, GARLAND_WARM])
			var middle := from.lerp(to, 0.5) - Vector3.UP * (sag + 0.25)
			_star(wires[chunk], dots[chunk], middle, (to - from).normalized(), across, STAR_RADIUS)
			for t in [0.22, 0.78]:
				var small: Vector3 = from.lerp(to, t) - Vector3.UP * (sag * 4.0 * t * (1.0 - t) + 0.75)
				_star(wires[chunk], dots[chunk], small, (to - from).normalized(), across, STAR_RADIUS * 0.5)
		else:
			thin.fill(0.022)
			_tube(wires[chunk], line, thin, 4, Color(0.05, 0.05, 0.06), Vector2.ZERO, false, across)
			var bulbs := int(span / GARLAND_BULB_SPACING)
			for i in bulbs:
				var t := (i + 0.5) / bulbs
				var at := from.lerp(to, t) - Vector3.UP * (sag * 4.0 * t * (1.0 - t) + 0.07)
				var colour: Color = GARLAND_WARM if count % 2 == 0 else GARLAND_COLOURS[i % GARLAND_COLOURS.size()]
				dots[chunk].append([at, GARLAND_BULB_RADIUS, colour])
		count += 1
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/sky_lamp.gdshader")
	material.set_shader_parameter("glow_energy", LAMP_LENS_ENERGY)
	for chunk in wires:
		var node := MeshInstance3D.new()
		node.mesh = wires[chunk].commit()
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 500.0
		node.add_to_group("sky_roadside")
		add_child(node)
		var glow := _glow_dots(dots[chunk], GARLAND_ENERGY, 1.6, GARLAND_TWINKLE)
		glow.visibility_range_end = 900.0


## A lit star frame in the plane across the street: ten glowing rods and a bulb at every corner.
func _star(tool: SurfaceTool, dots: Array, centre: Vector3, wide: Vector3, across: Vector3, radius: float) -> void:
	var corners := []
	for k in 10:
		var angle := TAU * k / 10.0
		corners.append(centre + (wide * sin(angle) + Vector3.UP * cos(angle)) * (radius if k % 2 == 0 else radius * 0.42))
	for k in 10:
		_tube(tool, [corners[k], corners[(k + 1) % 10]], [0.045, 0.045], 4, STAR_COLOUR, Vector2(1.0, 0.0), false, across)
		dots.append([corners[k], GARLAND_BULB_RADIUS * 1.2, STAR_COLOUR])
		dots.append([corners[k].lerp(corners[(k + 1) % 10], 0.5), GARLAND_BULB_RADIUS * 0.9, STAR_COLOUR])
	dots.append([centre, radius * 2.6, Color(STAR_COLOUR, 0.22)])


# ---------------------------------------------------------------------------------------------
# Mesh helpers
# ---------------------------------------------------------------------------------------------

func _instances(mesh: Mesh, places: Array, material: Material, colours := []) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = not colours.is_empty()
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
		if many.use_colors:
			many.set_instance_color(i, colours[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_to_group("sky_roadside")  # The groups let a test harness switch parts off in a running game.
	add_child(node)
	return node


## Soft dots of light that face the camera. `dots` holds [position, radius, colour] rows.
func _glow_dots(dots: Array, energy: float, min_pixels := 3.0, twinkle := 0.0) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var places := []
	var colours := []
	for dot in dots:
		places.append(Transform3D(Basis().scaled(Vector3.ONE * dot[1]), dot[0]))
		colours.append(dot[2])
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/sky_glow.gdshader")
	material.set_shader_parameter("energy", energy)
	material.set_shader_parameter("haze", FOG_DENSITY)
	material.set_shader_parameter("min_pixels", min_pixels)
	material.set_shader_parameter("twinkle", twinkle)
	return _instances(quad, places, material, colours)


## A round tube through `points`, one radius per point. The points lie in one plane, and `across`
## is the normal of that plane (the XY plane by default). `mark` goes to the shader: x = 1 glows, y = metal.
func _tube(tool: SurfaceTool, points: Array, radii: Array, sides: int, colour: Color, mark := Vector2.ZERO, caps := true, across := Vector3.BACK) -> void:
	var rings := []
	for i in points.size():
		var before: Vector3 = points[maxi(i - 1, 0)]
		var after: Vector3 = points[mini(i + 1, points.size() - 1)]
		var tangent := (after - before).normalized()
		var normal := across.cross(tangent).normalized()
		var ring := []
		for k in sides:
			var angle := TAU * (k + 0.5) / sides
			var out := normal * cos(angle) + across * sin(angle)
			ring.append([points[i] + out * radii[i], out])
		rings.append(ring)
	tool.set_color(colour)
	tool.set_uv(mark)
	for i in rings.size() - 1:
		for k in sides:
			var next := (k + 1) % sides
			for corner in [rings[i][k], rings[i + 1][k], rings[i + 1][next], rings[i][k], rings[i + 1][next], rings[i][next]]:
				tool.set_normal(corner[1])
				tool.add_vertex(corner[0])
	if caps:
		var last := rings.size() - 1
		var up := (points[last] - points[last - 1] as Vector3).normalized()
		var down := (points[0] - points[1] as Vector3).normalized()
		for k in sides:
			var next := (k + 1) % sides
			tool.set_normal(up)
			tool.add_vertex(points[last])
			tool.add_vertex(rings[last][next][0])
			tool.add_vertex(rings[last][k][0])
			tool.set_normal(down)
			tool.add_vertex(points[0])
			tool.add_vertex(rings[0][k][0])
			tool.add_vertex(rings[0][next][0])


func _box(tool: SurfaceTool, centre: Vector3, size: Vector3, colour: Color, mark := Vector2.ZERO, turn := Basis()) -> void:
	tool.set_color(colour)
	tool.set_uv(mark)
	var half := size * 0.5
	# For every face: normal, then two edge directions with u x v = normal.
	var faces := [
		[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
		[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]
	for face in faces:
		var n: Vector3 = face[0] * half
		var u: Vector3 = face[1] * half
		var v: Vector3 = face[2] * half
		tool.set_normal(turn * face[0])
		for corner in [n - u - v, n - u + v, n + u + v, n - u - v, n + u + v, n + u - v]:
			tool.add_vertex(centre + turn * corner)


const PAINT_METAL := Color(0.16, 0.18, 0.22)
const PAINT_SNOW := Color(0.90, 0.94, 1.0)
const PAINT_LENS := Color(1.0, 0.84, 0.60)


## An 8 m mast with a curved arm over the road. The post stands at the origin, the road is at +X.
func _mast_mesh() -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal := Vector2(0.0, 0.7)
	_tube(tool, [Vector3(0, -0.3, 0), Vector3(0, 0.9, 0), Vector3(0, 1.0, 0)], [0.15, 0.15, 0.10], 8, PAINT_METAL, metal)
	_tube(tool, [Vector3(0, 1.0, 0), Vector3(0, 7.2, 0)], [0.10, 0.065], 8, PAINT_METAL, metal, false)
	_tube(tool, [Vector3(0, 7.2, 0), Vector3(0.06, 7.7, 0), Vector3(0.38, 8.05, 0), Vector3(0.95, 8.2, 0), Vector3(1.65, 8.22, 0)],
		[0.065, 0.06, 0.055, 0.05, 0.05], 6, PAINT_METAL, metal, false)
	_box(tool, Vector3(2.05, 8.22, 0), Vector3(0.95, 0.13, 0.36), PAINT_METAL, metal)
	_box(tool, Vector3(2.10, 8.14, 0), Vector3(0.70, 0.04, 0.26), PAINT_LENS, Vector2(1.0, 0.0))
	_box(tool, Vector3(2.03, 8.32, 0), Vector3(0.88, 0.08, 0.32), PAINT_SNOW)
	_tube(tool, [Vector3(0, -0.05, 0), Vector3(0, 0.12, 0)], [0.42, 0.20], 8, PAINT_SNOW)  # Snow around the foot.
	return tool.commit()


## A lantern for the city centre: on a 4 m post, or on a bracket from a wall (origin on the wall, road at +X).
func _lantern_mesh(on_wall: bool) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal := Vector2(0.0, 0.7)
	var glass := Vector2(1.0, 0.0)
	var foot := Vector3(0, 3.5, 0)  # Under the glass.
	if on_wall:
		foot = Vector3(1.0, 3.85, 0)
		_box(tool, Vector3(0.03, 4.75, 0), Vector3(0.06, 0.7, 0.22), PAINT_METAL, metal)
		_tube(tool, [Vector3(0.0, 4.55, 0), Vector3(0.5, 4.95, 0), Vector3(1.0, 5.0, 0)], [0.04, 0.04, 0.035], 6, PAINT_METAL, metal)
		_tube(tool, [Vector3(0.0, 5.0, 0), Vector3(1.0, 5.0, 0)], [0.035, 0.035], 6, PAINT_METAL, metal)
		_tube(tool, [Vector3(1.0, 5.0, 0), Vector3(1.0, 4.8, 0)], [0.025, 0.025], 6, PAINT_METAL, metal)
	else:
		_tube(tool, [Vector3(0, -0.3, 0), Vector3(0, 0.18, 0), Vector3(0, 0.25, 0), Vector3(0, 1.0, 0), Vector3(0, 1.08, 0)],
			[0.24, 0.24, 0.15, 0.12, 0.16], 8, PAINT_METAL, metal)
		_tube(tool, [Vector3(0, 1.08, 0), Vector3(0, 1.16, 0), Vector3(0, 3.3, 0), Vector3(0, 3.5, 0)], [0.16, 0.08, 0.06, 0.17], 8, PAINT_METAL, metal)
		_tube(tool, [Vector3(0, -0.05, 0), Vector3(0, 0.14, 0)], [0.5, 0.26], 8, PAINT_SNOW)
	_tube(tool, [foot, foot + Vector3(0, 0.06, 0)], [0.17, 0.19], 6, PAINT_METAL, metal)
	_tube(tool, [foot + Vector3(0, 0.06, 0), foot + Vector3(0, 0.66, 0)], [0.17, 0.27], 6, PAINT_LENS, glass, false)
	_tube(tool, [foot + Vector3(0, 0.66, 0), foot + Vector3(0, 0.70, 0), foot + Vector3(0, 0.98, 0)], [0.33, 0.33, 0.04], 6, PAINT_METAL, metal)
	_tube(tool, [foot + Vector3(0, 0.74, 0), foot + Vector3(0, 1.03, 0)], [0.29, 0.03], 6, PAINT_SNOW)
	return tool.commit()


func _process(delta: float) -> void:
	if _off.has("all") or env == null:
		return
	_blend_tunnel(delta)
	if snow_material != null:
		snow_material.set_shader_parameter("camera_velocity", _eye_velocity)
		snow_material.set_shader_parameter("amount", 1.0 - smoothstep(0.0, 0.7, tunnel_blend))
	# main.gd sets the spark colour by turbo level. The glow follows it.
	if main.sparks != null and main.sparks.emitting:
		var spark: StandardMaterial3D = main.sparks.draw_pass_1.material
		if spark.emission != spark.albedo_color:
			spark.emission = spark.albedo_color


## The camera moves on physics ticks, so its speed is measured there. The snow streaks use it.
func _physics_process(delta: float) -> void:
	var view := get_viewport().get_camera_3d()
	if view == null:
		return
	var eye := view.global_position
	var velocity := (eye - _last_eye) / maxf(delta, 0.0001)
	_last_eye = eye
	if velocity.length() > 90.0:
		velocity = Vector3.ZERO  # A cut to another place, not a move.
	_eye_velocity = _eye_velocity.lerp(velocity, 0.4)


## Inside a tunnel the moon and the sky must not light the scene. They are global, so they fade
## with the depth of the camera in the tunnel, and the haze takes the colour of the tunnel light.
func _blend_tunnel(delta: float) -> void:
	var view := get_viewport().get_camera_3d()
	if view == null or main == null:
		return
	var curve: Curve3D = main.curve
	var eye := view.global_position
	var offset := curve.get_closest_offset(eye)
	var target := 0.0
	if eye.distance_to(curve.sample_baked(offset)) < 16.0:
		var to_curve: float = main._route_scale()
		for index in main.route["tunnels"].size():
			var tunnel: Array = main.route["tunnels"][index]
			var depth := minf(offset - tunnel[0] * to_curve, tunnel[1] * to_curve - offset)
			if depth > -TUNNEL_FADE_OUTSIDE:
				target = smoothstep(-TUNNEL_FADE_OUTSIDE, TUNNEL_FADE_INSIDE, depth)
				tunnel_colour = TUNNEL_COLOURS[index % TUNNEL_COLOURS.size()]
	tunnel_blend = move_toward(tunnel_blend, target, delta * 4.0)
	var t := tunnel_blend
	moon.light_energy = _number("moon", MOON_ENERGY) * (1.0 - t)
	# Ambient energy also scales the sky reflections, so the flat colour is raised to make up for it.
	var energy := lerpf(_number("ambient", AMBIENT_ENERGY), 0.2, t)
	env.ambient_light_energy = energy
	env.ambient_light_sky_contribution = AMBIENT_SKY_SHARE * (1.0 - t)
	env.ambient_light_color = AMBIENT_COLOUR.lerp(tunnel_colour * (TUNNEL_AMBIENT / 0.2), t)
	env.fog_light_color = FOG_COLOUR.lerp(tunnel_colour * 0.10, t)
	env.fog_density = lerpf(_number("fog", FOG_DENSITY), TUNNEL_FOG_DENSITY, t)
	env.fog_aerial_perspective = FOG_SKY_BLEND * (1.0 - t)
	env.fog_sun_scatter = FOG_MOON_SCATTER * (1.0 - t)


## True when a route offset lies in a tunnel, or within `margin` metres of a portal.
func in_tunnel(offset: float, margin := 0.0) -> bool:
	var scale_to_curve: float = main._route_scale()
	for tunnel in main.route["tunnels"]:
		if offset > tunnel[0] * scale_to_curve - margin and offset < tunnel[1] * scale_to_curve + margin:
			return true
	return false
