extends Node3D
## GROUND module: the materials of the city mesh (terrain, roads, buildings, water, bridges, tunnels).
## main.gd calls dress(city) at the top of _build_world. The look is set by the constants below.
## The shaders need the vertex data that ground_bake.gd adds at import. Without it the city keeps city.gdshader.

const ENABLED := true  # false gives the old look: one flat shader on everything. Use it to measure the cost.

# Snow.
const SNOW_COLOUR := Color(0.84, 0.89, 0.96)
const SNOW_SHADE := Color(0.60, 0.71, 0.90)  # Wind crust and hollows.
const SNOW_TILE := 2.6  # Metres per repeat of the snow normal map.
const SNOW_BUMP := 0.9
const SNOW_ROUGHNESS := 0.78
const SPARKLE_DENSITY := 0.05  # Share of the crystal cells that sparkle.
const SPARKLE_CELL := 0.035  # Metres.
const SPARKLE_ROUGHNESS := 0.2  # Lower is sharper and brighter.
const SPARKLE_REACH := 90.0  # Metres.
const ROCK_COLOUR := Color(0.17, 0.175, 0.19)
const ROCK_SLOPE := 0.215  # 1 - normal.y where the snow gives way to rock. 0.215 is a slope of 38 degrees.
const ROCK_TILE := 7.0  # Metres per repeat of the rock texture.
const SHORE_COLOUR := Color(0.30, 0.38, 0.46)

# Snowbanks along the roads. Their shape is set in ground_bake.gd (BANK_PROFILE), at import.
const DIRT_COLOUR := Color(0.30, 0.28, 0.27)
const DIRT_AMOUNT := 0.5  # 0 = clean banks, 1 = brown slush.
const BANK_VISIBLE := 420.0  # Metres. Further away the banks are not drawn.

# Roads.
const ASPHALT_TINT := Color(0.55, 0.57, 0.62)
const ASPHALT_TILE := 3.4
const WET_AMOUNT := 0.7  # 0 = dry, 1 = wet everywhere.
const WET_ROUGHNESS := 0.26
const WET_DARKEN := 0.6
const FROST_AMOUNT := 0.35
const PACKED_SNOW := 0.28  # 0 = bare road, 1 = mostly white.
const PAINT_COLOUR := Color(0.82, 0.82, 0.78)  # Zebra crossings.
const ZEBRA_BEFORE_STOP := 13.0  # Metres from a stop back to its zebra crossing.

# Buildings. One colour per wall colour code of tools/build_city.py (WALLS).
const WOOD_COLOURS := [Color(0.93, 0.92, 0.88), Color(0.86, 0.80, 0.66), Color(0.50, 0.13, 0.10), Color(0.80, 0.60, 0.24),
	Color(0.40, 0.48, 0.56), Color(0.33, 0.12, 0.10), Color(0.95, 0.95, 0.93)]
const BLOCK_COLOURS := [Color(0.85, 0.82, 0.76), Color(0.80, 0.73, 0.60), Color(0.60, 0.27, 0.19), Color(0.76, 0.60, 0.36),
	Color(0.52, 0.52, 0.51), Color(0.40, 0.19, 0.15), Color(0.90, 0.89, 0.86)]
const TRIM_COLOUR := Color(0.92, 0.92, 0.90)
const LAMP_WARM := Color(1.0, 0.72, 0.40)
const LAMP_COOL := Color(1.0, 0.90, 0.74)
const STAR_COLOUR := Color(1.0, 0.45, 0.16)
const WINDOW_ENERGY := 1.1  # Emission of a lit room.
const SHOP_ENERGY := 1.3
const ADVENT_ENERGY := 5.0  # Candlesticks and paper stars in the windows.
const PORCH_ENERGY := 2.5  # The lamp beside a door.
const LIT_HOMES := 0.55  # Share of lit windows.
const LIT_BLOCKS := 0.38
const ADVENT_SHARE := 0.4  # Share of windows with a candlestick or a star.

# Water, bridges, tunnels.
const WATER_COLOUR := Color(0.012, 0.03, 0.055)
const WAVE_HEIGHT := 0.22
const WAVE_SPEED := 0.35
const TUNNEL_LIGHT_ENERGY := 7.0  # Emission of the strip lights in the tunnel roof.

const Bake := preload("res://ground/ground_bake.gd")
const TEXTURES := "res://assets/third_party/polyhaven/%s/%s_%s"
const FACADES := ["red_brick_03", "painted_plaster_wall", "white_planks_clean", "concrete_wall_008"]


func dress(city: Node3D, route: Dictionary) -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--ground-bake") and not Bake.is_baked(city):
		Bake.bake_city(city, route)  # For work on the bake itself. The import does this once for everybody.
	if args.has("--ground-edges") and city.find_children("edges*", "MeshInstance3D", true, false).is_empty():
		Bake.bake_edges(city, route)
	if not Bake.is_baked(city):
		push_warning("GROUND: city.glb was imported without the data of ground_bake.gd version %d. The city keeps its old look. Reimport city.glb (delete game/.godot/imported/city.glb-*)." % Bake.VERSION)
	preload("res://ground/tunnel_cut.gd").prepare(city, route)
	if not ENABLED or args.has("--ground-off") or not Bake.is_baked(city):
		_dress_plain(city)
		return
	add_child(preload("res://assets/winter.scn").instantiate())
	var noise: Texture2D = load("res://ground/ground_noise.png")
	var snow_nor: Texture2D = _texture("snow_02", "nor.jpg")
	var shared := {"noise_tex": noise, "snow_nor": snow_nor, "snow_colour": SNOW_COLOUR, "snow_shade": SNOW_SHADE,
		"snow_tile": SNOW_TILE, "snow_bump": SNOW_BUMP, "snow_roughness": SNOW_ROUGHNESS,
		"sparkle_density": SPARKLE_DENSITY, "sparkle_cell": SPARKLE_CELL, "sparkle_roughness": SPARKLE_ROUGHNESS,
		"sparkle_reach": SPARKLE_REACH}
	var terrain := _material("ground_terrain", shared, {"rock_colour": ROCK_COLOUR, "shore_colour": SHORE_COLOUR,
		"rock_slope": ROCK_SLOPE, "rock_tile": ROCK_TILE,
		"rock_ar": _texture("rock_face_03", "ar.webp"), "rock_nor": _texture("rock_face_03", "nor.jpg")})
	var road := _material("ground_road", shared, {
		"asphalt_ar": _texture("asphalt_02", "ar.webp"), "asphalt_nor": _texture("asphalt_02", "nor.jpg"),
		"frost_ar": _texture("asphalt_snow", "ar.webp"), "frost_nor": _texture("asphalt_snow", "nor.jpg"),
		"asphalt_tint": ASPHALT_TINT, "asphalt_tile": ASPHALT_TILE, "wet_amount": WET_AMOUNT,
		"wet_roughness": WET_ROUGHNESS, "wet_darken": WET_DARKEN, "frost_amount": FROST_AMOUNT,
		"packed_snow": PACKED_SNOW, "tunnels": _tunnels(route), "stop_tex": _zebras(route),
		"route_length": route["length_m"], "paint_colour": PAINT_COLOUR})
	var building := _material("ground_building", shared, {
		"facade_ar": _layers("ar.webp"), "facade_nor": _layers("nor.jpg"),
		"wood_colours": PackedColorArray(WOOD_COLOURS), "block_colours": PackedColorArray(BLOCK_COLOURS),
		"trim_colour": TRIM_COLOUR, "lamp_warm": LAMP_WARM, "lamp_cool": LAMP_COOL, "star_colour": STAR_COLOUR,
		"window_energy": WINDOW_ENERGY, "shop_energy": SHOP_ENERGY, "advent_energy": ADVENT_ENERGY,
		"porch_energy": PORCH_ENERGY, "lit_homes": LIT_HOMES, "lit_blocks": LIT_BLOCKS, "advent_share": ADVENT_SHARE})
	var water := _material("ground_water", {}, {"noise_tex": noise, "water_colour": WATER_COLOUR,
		"wave_height": WAVE_HEIGHT, "wave_speed": WAVE_SPEED})
	var bores := PackedVector4Array()
	for tunnel in route.tunnels:
		var a: Array = route.path[floori(tunnel[0] / Bake.PATH_STEP)]
		var b: Array = route.path[floori(tunnel[1] / Bake.PATH_STEP)]
		var axis := Vector2(b[0] - a[0], b[1] - a[1]).normalized()
		bores.append(Vector4((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5, axis.x, axis.y))
	var count := bores.size()
	bores.resize(4)
	var span := _material("ground_span", shared, {
		"bores": bores, "bore_count": mini(count, 4),
		"concrete_ar": _texture("concrete_wall_008", "ar.webp"), "concrete_nor": _texture("concrete_wall_008", "nor.jpg"),
		"light_energy": TUNNEL_LIGHT_ENERGY})
	var edge := _material("ground_edge", shared, {"dirt_colour": DIRT_COLOUR, "dirt_amount": DIRT_AMOUNT})
	for node in city.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node
		var label := String(mesh.name)
		if label.begins_with("edges"):
			mesh.material_override = edge
			mesh.visibility_range_end = BANK_VISIBLE
		elif label.begins_with("buildings"):
			mesh.material_override = building
		elif label.begins_with("ground"):
			mesh.material_override = terrain
		elif label.begins_with("roads") or label.begins_with("span_deck"):
			mesh.material_override = road
		elif label.begins_with("span_walls"):
			mesh.material_override = span
		elif label.begins_with("water"):
			mesh.material_override = water


## The look before this module: one shader, windows on the buildings.
func _dress_plain(city: Node3D) -> void:
	var city_material := ShaderMaterial.new()
	city_material.shader = load("res://city.gdshader")
	var plain_material: ShaderMaterial = city_material.duplicate()
	plain_material.set_shader_parameter("windows", false)
	var terrain_material: ShaderMaterial = plain_material.duplicate()
	terrain_material.set_shader_parameter("terrain", true)
	for mesh in city.find_children("*", "MeshInstance3D", true, false):
		var is_building: bool = String(mesh.name).begins_with("buildings")
		mesh.material_override = city_material if is_building else plain_material
		if String(mesh.name).begins_with("ground"):
			mesh.material_override = terrain_material
		mesh.visible = not String(mesh.name).begins_with("edges")


## A strip texture for the road shader: for each 8 m of the route, the route metres of the nearest zebra crossing.
## Green stores route elevation so an overpass does not inherit markings from a lower road.
func _zebras(route: Dictionary) -> ImageTexture:
	var crossings := PackedFloat32Array()
	for stop in route["stops"]:
		var at: float = stop["along_m"] - ZEBRA_BEFORE_STOP
		var in_tunnel := false
		for tunnel in route["tunnels"]:
			in_tunnel = in_tunnel or (at > tunnel[0] - 30.0 and at < tunnel[1] + 30.0)
		if at > 20.0 and not in_tunnel:
			crossings.append(at)
	var width := 2048
	var data := PackedFloat32Array()
	data.resize(width * 2)
	for i in width:
		var metres: float = (i + 0.5) / width * route["length_m"]
		var best := -1000.0
		for at in crossings:
			if absf(at - metres) < absf(best - metres):
				best = at
		data[2 * i] = best
		var sample := metres / Bake.PATH_STEP
		var index := mini(floori(sample), route.heights.size() - 2)
		data[2 * i + 1] = lerpf(route.heights[index], route.heights[index + 1], sample - index)
	var image := Image.create_from_data(width, 1, false, Image.FORMAT_RGF, data.to_byte_array())
	return ImageTexture.create_from_image(image)


## Start and end of each tunnel in route metres, for the road shader: no snow under a roof.
func _tunnels(route: Dictionary) -> PackedVector2Array:
	var ranges := PackedVector2Array()
	for tunnel in route["tunnels"]:
		ranges.append(Vector2(tunnel[0], tunnel[1]))
	ranges.resize(4)  # The shader has room for four. Empty ranges do nothing.
	return ranges


func _material(shader: String, shared: Dictionary, own: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://ground/%s.gdshader" % shader)
	for values in [shared, own]:
		for key in values:
			material.set_shader_parameter(key, values[key])
	return material


func _texture(asset: String, map: String) -> Texture2D:
	return load(TEXTURES % [asset, asset, map])


## The four wall materials as one texture array, so the building shader needs one lookup for any of them.
func _layers(map: String) -> Texture2DArray:
	var images: Array[Image] = []
	for asset in FACADES:
		images.append(_texture(asset, map).get_image())
	var layers := Texture2DArray.new()
	layers.create_from_images(images)
	return layers
