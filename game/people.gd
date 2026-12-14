class_name People
extends Node3D
## PEOPLE module: the stops (beacon, label, shelter, passengers), the course items and their effects.
## `main.gd` calls in from `_build_course`, `_item_node`, the stop loop of `_update_hud`, `_board`,
## `_launch`, `_knock` and `_take`. Everything per frame runs in `_process` here.
## The models come from `tools/build_people.py`. Their material names are roles, see `_make_materials`.

# ------------------------------------------------------------------------------------------ tunables
const ENABLED := true  # False hides everything this module draws and stops its per-frame work. For cost checks.

# Stop beacon. The game logic keeps the two levels: the next stop is strong, the others are faint.
const BEACON_COLOUR := Color(1.0, 0.72, 0.1)
const BEACON_NEXT := 1.0
const BEACON_OTHER := 0.27
const BEACON_HEIGHT := 20.0
const BEAM_HEIGHT := 70.0  # The thin beam in the middle. It shows the stop from far away.
const BEAM_RADIUS := 1.0
const BEACON_BRIGHT := 1.6
const BEACON_BODY := 0.18  # Opacity of the column wall at the ground. The crowd must show through it.
const BEACON_RINGS := 0.2  # Opacity of the rings that climb the column.
const BEAM_NEAR := 45.0  # The far beam fades out between this distance and BEAM_FAR, so it never hangs over the stop.
const BEAM_FAR := 130.0

# Stop furniture, metres.
const KERB_GAP := 1.0  # Road edge to the front row of passengers.
const SHELTER_GAP := 3.5  # Road edge to the middle of the shelter.
const SHELTER_DEPTH := 1.8
const SHELTER_LENGTH := 4.8
const MIN_ROAD_HALF := 3.2  # The kerb is never closer to the route than this. The bus needs the room.
const MAX_ROAD_HALF := 9.0
const BUS_ROOM := 1.7  # Free metres to the right of the stop point, for a bus that parks on it.
const STOP_LIGHT_COLOUR := Color("ffc873")
const STOP_LIGHT_ENERGY := 2.2
const STOP_LIGHT_RANGE := 15.0
const BENCH_SEAT := 0.47  # Metres from the ground to where a sitting passenger rests.
const BENCH_BACK := 0.3  # Metres from the middle of the shelter back to the middle of the seat.
const SIGN_COLOUR := Color("fff1cf")  # The stop name on the roof edge.
const SIGN_DRAW_RANGE := 150.0

# Passengers.
const PERSON_SCALE := 2.55  # The Kenney characters are 0.66 units tall. This makes them about 1.7 m plus hat.
const NISSE_SCALE := 2.9
const PERSON_FILL := 0.14  # Own light of the characters, as a share of their colour.
const PROP_FILL := 0.32  # The same for cones, ramps and snow poles. They must read before the headlights reach them.
const ANIMATE_RANGE := 170.0  # Passengers further from the camera than this stand still.
const PEOPLE_DRAW_RANGE := 520.0
const HOP_HEIGHT := 0.34  # Metres, for the ones that jump when the bus comes.
const LEAP_HEIGHT := 1.5  # Metres, top of the arc into the bus.

# Lit parts.
const GLOW_STRENGTH := 2.6
const POSTER_STRENGTH := 1.5
const POWERUP_STRENGTH := 1.3
const AURA_COLOURS := {"coffee": Color("ffb45e"), "clock": Color("5eea9a"), "double": Color("ffd23f")}
const AURA_STRENGTH := 0.85
const HALO_ALPHA := 0.7
const HALO_SIZE := 6.5  # Metres across. The halo marks a power-up from far away.
const ITEM_DRAW_RANGE := 600.0

var main: Node3D
var materials := {}  # Role name to material.
var variants := []  # Passenger models, from data/people_models.json.
var sites := []  # One per stop: where things stand and who waits there.
var person_of := {}  # Passenger node to its dictionary.
var actors := []  # Nisser: {item, node, model, rig, phase, yaw}.
var item_of := {}  # Item node to its entry in `extras`.
var extras := []  # Per course item: {node, kind, aura, halo}.
var placed := false
var clock := 0.0
var last_round_clock := 0.0
var fx_pool := []
var fx_next := 0
var flat_mesh: QuadMesh
var poster_mesh: QuadMesh
var posters := []  # One material per drawing.
var signs := []  # Stop names waiting for their size: [label, widest, tallest].
var spray: GPUParticles3D  # Snow from the front of the bus in a drift.


## Seven-bone Kenney skeleton, posed by code. Angles are in the axes of the model: X to its left, Y up, Z forward.
class Rig:
	var skeleton: Skeleton3D
	var id := {}
	var rest := {}
	var frame := {}
	var root_at := Vector3.ZERO

	func _init(model: Node3D) -> void:
		skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
		for i in skeleton.get_bone_count():
			var bone := skeleton.get_bone_name(i)
			id[bone] = i
			rest[bone] = skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
			frame[bone] = skeleton.get_bone_global_rest(i).basis.get_rotation_quaternion()
		root_at = skeleton.get_bone_rest(id["root"]).origin

	## Pitch (nod forward), yaw (turn left) and roll (lean to its left), in degrees. Roll first, then pitch, then yaw.
	func turn(bone: String, pitch: float, yaw: float, roll: float) -> void:
		var q := Quaternion(Vector3.UP, deg_to_rad(yaw)) * Quaternion(Vector3.RIGHT, deg_to_rad(pitch)) * Quaternion(Vector3.BACK, deg_to_rad(roll))
		var f: Quaternion = frame[bone]
		skeleton.set_bone_pose_rotation(id[bone], rest[bone] * (f.inverse() * q * f))

	## An arm. `down` is degrees below level (negative is raised), `swing` is degrees forward.
	func arm(left: bool, down: float, swing := 0.0) -> void:
		var side := 1.0 if left else -1.0
		turn("arm-left" if left else "arm-right", 0.0, -swing * side, -down * side)

	func leg(left: bool, forward: float, out := 0.0) -> void:
		turn("leg-left" if left else "leg-right", -forward, 0.0, out * (1.0 if left else -1.0))

	func lift(height: float) -> void:
		skeleton.set_bone_pose_position(id["root"], root_at + Vector3.UP * height)


func setup(main_node: Node3D) -> void:
	main = main_node
	_make_materials()
	var text := FileAccess.get_file_as_string("res://data/people_models.json")
	variants = JSON.parse_string(text) if text != "" else []
	flat_mesh = QuadMesh.new()
	poster_mesh = QuadMesh.new()
	poster_mesh.size = Vector2(1.14, 1.84)
	for design in 4:
		posters.append(_shader("people_poster", {"design": design, "strength": POSTER_STRENGTH}))
	spray = _make_burst()
	spray.one_shot = false
	spray.explosiveness = 0.0
	spray.amount = 70
	spray.lifetime = 0.7
	var throw: ParticleProcessMaterial = spray.process_material
	throw.initial_velocity_min = 4.0
	throw.initial_velocity_max = 11.0
	throw.gravity = Vector3(0, -12.0, 0)
	throw.color = Color("f2f6ff")
	throw.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	throw.emission_box_extents = Vector3(1.3, 0.2, 0.4)
	spray.draw_pass_1.size = Vector2(0.4, 0.4)
	add_child(spray)
	for i in 8:
		var burst := _make_burst()
		add_child(burst)
		fx_pool.append(burst)


func _shader(file: String, values := {}) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/%s.gdshader" % file)
	for key in values:
		material.set_shader_parameter(key, values[key])
	return material


## One material per role. The models carry the colours in their vertices.
func _make_materials() -> void:
	var matte := StandardMaterial3D.new()
	matte.vertex_color_use_as_albedo = true
	matte.roughness = 0.85
	materials["matte"] = matte
	var gloss: StandardMaterial3D = matte.duplicate()
	gloss.roughness = 0.28
	materials["gloss"] = gloss
	var metal: StandardMaterial3D = matte.duplicate()
	metal.roughness = 0.38
	metal.metallic = 0.75
	materials["metal"] = metal
	var snow: StandardMaterial3D = matte.duplicate()
	snow.roughness = 0.6
	snow.rim_enabled = true
	snow.rim = 0.25
	snow.emission_enabled = true
	snow.emission = Color("9fb6e0")
	snow.emission_energy_multiplier = 0.08
	materials["snow"] = snow
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.72, 0.88, 1.0, 0.2)
	glass.roughness = 0.06
	glass.metallic = 0.3
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	materials["glass"] = glass
	materials["glow"] = _shader("people_glow", {"strength": GLOW_STRENGTH})
	materials["chase"] = _shader("people_glow", {"strength": GLOW_STRENGTH, "chase": 1.0})
	materials["power"] = _shader("people_glow", {"strength": POWERUP_STRENGTH, "roughness": 0.3})
	materials["character"] = _shader("people_character", {"fill": PERSON_FILL})
	materials["lit"] = _shader("people_character", {"fill": PROP_FILL, "roughness": 0.6})
	materials["steam"] = _shader("people_steam")


func _model(model_name: String) -> Node3D:
	var node: Node3D = load("res://assets/models/%s.glb" % model_name).instantiate()
	_dress(node)
	return node


## Swaps the role materials of a model for the real ones.
func _dress(node: Node3D, role_for_matte := "") -> void:
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(surface)
			if material == null:
				continue
			var role_name := material.resource_name.trim_prefix("people_")
			if role_name == "matte" and role_for_matte != "":
				role_name = role_for_matte
			if materials.has(role_name) and material.resource_name.begins_with("people_"):
				mesh.set_surface_override_material(surface, materials[role_name])


func _hash(a: int, b: int) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0)


func _facing(direction: Vector3) -> Basis:
	return Basis.looking_at(direction, Vector3.UP, true)  # The Kenney models face +Z.


# --------------------------------------------------------------------------------------------- stops

## Builds one stop and fills `beacon`, `label` and `people` in the stop dictionary.
func build_stop(stop: Dictionary, index: int) -> void:
	var beacon := Node3D.new()
	beacon.position = stop["pos"]
	var column := MeshInstance3D.new()
	var pillar := CylinderMesh.new()
	pillar.top_radius = main.STOP_RADIUS
	pillar.bottom_radius = main.STOP_RADIUS
	pillar.height = BEACON_HEIGHT + 4.0
	pillar.radial_segments = 48
	pillar.rings = 1
	pillar.cap_top = false
	pillar.cap_bottom = false
	column.mesh = pillar
	column.position.y = BEACON_HEIGHT * 0.5 - 2.0  # Two metres go into the ground, for stops on a slope.
	var column_material := _shader("people_beacon", {"colour": BEACON_COLOUR, "base": -BEACON_HEIGHT * 0.5 + 2.0,
		"height": BEACON_HEIGHT, "bright": BEACON_BRIGHT, "body": BEACON_BODY, "rings": BEACON_RINGS, "strength": 0.0})
	column.material_override = column_material
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.add_child(column)
	var beam := MeshInstance3D.new()
	var thin := CylinderMesh.new()
	thin.top_radius = BEAM_RADIUS * 0.35
	thin.bottom_radius = BEAM_RADIUS
	thin.height = BEAM_HEIGHT
	thin.radial_segments = 12
	thin.rings = 1
	thin.cap_top = false
	thin.cap_bottom = false
	beam.mesh = thin
	beam.position.y = BEAM_HEIGHT * 0.5 + 5.0
	var beam_material := _shader("people_beacon", {"colour": BEACON_COLOUR, "base": -BEAM_HEIGHT * 0.5, "height": BEAM_HEIGHT,
		"body": 0.55, "rings": 0.0, "contact": 0.0, "soft_base": 10.0, "bright": BEACON_BRIGHT * 1.3, "strength": 0.0})
	beam.material_override = beam_material
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.add_child(beam)
	main.add_child(beacon)
	stop["beacon"] = beacon

	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0012
	label.font_size = 40
	label.outline_size = 12
	label.position = stop["pos"] + Vector3.UP * 12.0
	main.add_child(label)
	stop["label"] = label

	var shelter := _model("shelter")
	add_child(shelter)
	_furnish(shelter, stop["name"], index)
	var lamp := OmniLight3D.new()
	lamp.light_color = STOP_LIGHT_COLOUR
	lamp.light_energy = STOP_LIGHT_ENERGY
	lamp.omni_range = STOP_LIGHT_RANGE
	lamp.omni_attenuation = 1.2
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 260.0
	lamp.distance_fade_length = 60.0
	add_child(lamp)

	stop["people"] = []
	var start := (index * 7) % maxi(variants.size(), 1)
	for i in stop["count"]:
		var variant: Dictionary = variants[(start + i * 5) % variants.size()]
		var node := Node3D.new()  # The game moves, scales and hides this one. The model inside is ours.
		var model := _model(variant["name"])
		_dress(model, "character")
		var size := PERSON_SCALE * (0.94 + 0.12 * _hash(index, i))
		model.scale = Vector3.ONE * size
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			mesh.visibility_range_end = PEOPLE_DRAW_RANGE
			mesh.extra_cull_margin = 1.5  # The pose moves the limbs outside the rest box.
		node.add_child(model)
		main.add_child(node)
		var person := {"node": node, "spot": stop["pos"], "model": model, "rig": Rig.new(model), "size": size,
			"seed": _hash(index * 31 + 7, i * 17 + 3) * 100.0, "hold": variant.get("hold", ""), "hold_angle": variant.get("hold_angle", 0.0),
			"sit": false, "mood": 0.0, "leap": 0.0, "style": int(_hash(index + 11, i + 5) * 3.0), "order": i}
		stop["people"].append(person)
		person_of[node] = person
	var site := {"stop": stop, "index": index, "shelter": shelter, "lamp": lamp, "column": column_material, "beam": beam_material,
		"column_mesh": column, "beam_mesh": beam, "excited": false, "front": Vector3.ZERO}
	sites.append(site)
	_lay_out(site, MIN_ROAD_HALF + 1.0, 99.0, false)
	if not ENABLED:
		shelter.visible = false
		lamp.visible = false
		column.visible = false
		beam.visible = false
		for person in stop["people"]:
			person["model"].visible = false


## The parts of a shelter that are not in the model: the stop name, twice, and the two posters.
func _furnish(shelter: Node3D, stop_name: String, index: int) -> void:
	# [position, turn, widest, tallest]: the roof edge, and the plate under the stop sign.
	for place in [[Vector3(0.0, 2.95, 1.25), 0.0, 4.6, 0.26], [Vector3(-3.118, 2.58, 0.8), PI * 0.5, 0.64, 0.13]]:
		var sign := Label3D.new()
		sign.text = stop_name
		sign.font_size = 96
		sign.outline_size = 0
		sign.modulate = SIGN_COLOUR
		sign.shaded = false
		sign.double_sided = false
		sign.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		sign.visibility_range_end = SIGN_DRAW_RANGE
		sign.position = place[0]
		sign.rotation.y = place[1]
		sign.visible = false  # Until `_fit_signs` knows how wide the text is.
		shelter.add_child(sign)
		signs.append([sign, place[2], place[3]])
	for side in [1.0, -1.0]:
		var poster := MeshInstance3D.new()
		poster.mesh = poster_mesh
		poster.material_override = posters[(index + (0 if side > 0.0 else 2)) % posters.size()]
		poster.position = Vector3(2.4 + side * 0.112, 1.42, -0.12)
		poster.rotation.y = side * PI * 0.5
		poster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		poster.visibility_range_end = PEOPLE_DRAW_RANGE
		shelter.add_child(poster)


## Scales every stop name to its plate. The text has no size before the engine has drawn it once.
func _fit_signs() -> void:
	for entry in signs:
		var sign: Label3D = entry[0]
		var box := sign.get_aabb().size
		if box.x <= 0.0 or box.y <= 0.0:
			return
		sign.scale = Vector3.ONE * minf(entry[1] / box.x, entry[2] / box.y)
		sign.visible = true
	signs.clear()


## Height of the ground under a point, or `fallback` when nothing is there.
func _ground(at: Vector3, fallback: float, mask := Bus.ROAD_LAYER | Bus.DECK_LAYER | Bus.GROUND_LAYER) -> float:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 6.0, at + Vector3.DOWN * 8.0, mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"].y if not hit.is_empty() else fallback


func _on_road(at: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.5, at + Vector3.DOWN * 8.0, Bus.ROAD_LAYER | Bus.DECK_LAYER)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Measures the road edge and the nearest wall at every stop, then puts the furniture and the people there.
## It needs the physics world, so it runs on the first physics tick.
func _place_all() -> void:
	var space := get_world_3d().direct_space_state
	for site in sites:
		var stop: Dictionary = site["stop"]
		var along: float = stop["along"]
		var edge := MAX_ROAD_HALF
		for shift in [-9.0, 0.0, 9.0]:  # The narrowest of three cuts, so a side street does not count as road.
			var centre: Vector3 = main.curve.sample_baked(along + shift)
			var side: Vector3 = main._right_of(along + shift)
			var reach := 0.0
			while reach < MAX_ROAD_HALF and _on_road(centre + side * (reach + 0.25)):
				reach += 0.25
			edge = minf(edge, reach)
		var here: Vector3 = main.curve.sample_baked(along)
		var right: Vector3 = main._right_of(along)
		var forward := Vector3.UP.cross(right)
		var stop_offset: float = (stop["pos"] - here).dot(right)
		edge = clampf(maxf(edge, stop_offset + BUS_ROOM), MIN_ROAD_HALF, MAX_ROAD_HALF)
		var wall := 99.0
		for shift in [-2.4, 0.0, 2.4]:
			for height in [1.0, 2.6]:
				var from: Vector3 = here + forward * shift + Vector3.UP * height
				var query := PhysicsRayQueryParameters3D.create(from, from + right * 24.0, 1)
				var hit := space.intersect_ray(query)
				if not hit.is_empty():
					wall = minf(wall, (hit["position"] - from).dot(right))
		_lay_out(site, edge, wall, true)
	placed = true


## Puts the shelter, the lamp and the people of one stop in place. `edge` and `wall` are metres right of the route.
func _lay_out(site: Dictionary, edge: float, wall: float, snap: bool) -> void:
	var stop: Dictionary = site["stop"]
	var here: Vector3 = main.curve.sample_baked(stop["along"])
	var right: Vector3 = main._right_of(stop["along"])
	var forward := Vector3.UP.cross(right)
	var room := wall - edge
	var shelter_gap := clampf(room - SHELTER_DEPTH * 0.5 - 0.15, SHELTER_DEPTH * 0.5 + 0.2, SHELTER_GAP)
	var shelter_front := shelter_gap - SHELTER_DEPTH * 0.5
	var base_y: float = stop["pos"].y - 0.3
	var origin := Vector3(here.x, base_y, here.z)
	var shelter: Node3D = site["shelter"]
	var shelter_at := origin + right * (edge + shelter_gap)
	var front_at := origin + right * (edge + shelter_front)
	if snap:
		shelter_at.y = _ground(front_at, base_y)
	shelter.transform = Transform3D(Basis(-forward, Vector3.UP, -right), shelter_at)
	site["lamp"].position = shelter_at - right * 1.35 + Vector3.UP * 2.6  # Under the roof edge, over the kerb.
	site["front"] = front_at
	# Standing places: (metres along the road, metres out from the kerb). The first one talks, so it is in front.
	var slots := [Vector2(0.4, KERB_GAP), Vector2(-1.3, 1.95), Vector2(1.9, 1.75), Vector2(-0.95, -1.0), Vector2(-2.9, 1.1),
		Vector2(3.4, 1.15), Vector2(1.0, -1.0), Vector2(-4.3, 1.9)]
	var people: Array = stop["people"]
	var outside := 0
	for i in people.size():
		var person: Dictionary = people[i]
		var slot: Vector2 = slots[i % slots.size()]
		var jitter := Vector2(_hash(site["index"] + 3, i) - 0.5, _hash(site["index"] + 5, i + 9) - 0.5) * 0.5
		var spot: Vector3
		var turn := (_hash(site["index"] + 17, i + 2) - 0.5) * 0.7
		person["sit"] = slot.y < 0.0
		if person["sit"]:  # On the bench in the shelter.
			spot = shelter_at + forward * slot.x + right * BENCH_BACK
			turn *= 0.3
		else:
			var out := slot.y + jitter.y
			var along := slot.x + jitter.x
			if out > shelter_front - 0.75 and absf(along) < SHELTER_LENGTH * 0.5 + 0.6:  # No room in front: stand beside the shelter.
				out = minf(out, maxf(shelter_front - 0.75, 0.7))
				if out < 0.75 or shelter_front < 1.5:
					along = (SHELTER_LENGTH * 0.5 + 0.9 + outside * 0.75) * (1.0 if outside % 2 == 0 else -1.0)
					out = clampf(slot.y, 0.7, maxf(room - 0.6, 0.7))
					outside += 1
			spot = origin + right * (edge + out) + forward * along
			if snap:
				spot.y = _ground(spot, base_y)
			turn += -0.35 if along > 0.0 else 0.15  # Most look up the road, where the bus comes from.
		person["spot"] = spot
		person["face"] = (-right).rotated(Vector3.UP, turn)
		var node: Node3D = person["node"]
		node.position = spot
		node.basis = _facing(person["face"])
		person["model"].transform = Transform3D(Basis().scaled(Vector3.ONE * person["size"]), Vector3.ZERO)
		_pose_person(person, 0.0, Vector3.ZERO)


## Called for every stop on every tick: beacon strength and the mood of the crowd.
func show_stop(stop: Dictionary, is_next: bool, close: bool, playing: bool) -> void:
	var site: Dictionary = sites[stops_index(stop)]
	var gap: float = main.camera.global_position.distance_to(stop["pos"])
	var fade := clampf((gap - main.STOP_RADIUS - 6.0) / 40.0, 0.0, 1.0)  # Inside the column it would tint the whole screen.
	var strength := (BEACON_NEXT if is_next else BEACON_OTHER) * fade * (1.0 if playing else 0.0)
	if not ENABLED:
		strength = 0.0
	site["column"].set_shader_parameter("strength", strength)
	var beam := (BEACON_NEXT if is_next else BEACON_OTHER) * clampf((gap - BEAM_NEAR) / (BEAM_FAR - BEAM_NEAR), 0.0, 1.0)
	if not playing or not ENABLED:
		beam = 0.0
	site["beam"].set_shader_parameter("strength", beam)
	site["column_mesh"].visible = strength > 0.0
	site["beam_mesh"].visible = beam > 0.0
	site["excited"] = is_next and close and stop["restock"] <= 0.0 and playing


func stops_index(stop: Dictionary) -> int:
	if not stop.has("site"):
		for i in sites.size():
			if is_same(sites[i]["stop"], stop):
				stop["site"] = i
	return stop["site"]


## A passenger jumps into the bus. The timing is part of the game: 0.28 s each, 0.07 s apart, then gone.
func board(node: Node3D, order: int) -> void:
	var person: Dictionary = person_of.get(node, {})
	var from := node.position
	var hop := main.create_tween().set_parallel()
	hop.tween_method(func(k: float): _leap(node, person, from, k), 0.0, 1.0, 0.28).set_delay(order * 0.07)
	hop.tween_property(node, "scale", Vector3.ONE * 0.2, 0.28).set_delay(order * 0.07).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	hop.chain().tween_callback(func(): node.visible = false)
	if ENABLED and order % 2 == 0:
		_burst(from + Vector3.UP * 0.3, Color("eef4ff"), 10, 2.5, 0.5, 0.16, 6.0)


func _leap(node: Node3D, person: Dictionary, from: Vector3, k: float) -> void:
	var door: Vector3 = main.bus.global_position + Vector3.UP * 2.0
	node.position = from.lerp(door, k) + Vector3.UP * sin(k * PI) * LEAP_HEIGHT
	if not person.is_empty():
		person["leap"] = k


# --------------------------------------------------------------------------------------------- items

## Called once for every course item that is not a car, right after the model is in the tree.
func dress_item(node: Node3D, kind: String) -> void:
	_dress(node)
	var extra := {"node": node, "kind": kind}
	if kind == "nisse":
		_dress(node, "character")
		var rig_node: Node3D = node.get_child(0)
		var model := Node3D.new()  # Scale and the eased turn live here. The game owns the node above.
		node.remove_child(rig_node)
		model.add_child(rig_node)
		model.scale = Vector3.ONE * NISSE_SCALE
		node.add_child(model)
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			mesh.extra_cull_margin = 2.0
			mesh.visibility_range_end = ITEM_DRAW_RANGE
		var actor := {"node": node, "model": model, "rig": Rig.new(model), "phase": _hash(actors.size(), 4) * 6.0, "yaw": 0.0,
			"last_yaw": 0.0, "flying": false}
		actors.append(actor)
		_pose_nisse(actor, 0.0, 0.0)
		extra["actor"] = actor
	elif AURA_COLOURS.has(kind):
		_dress(node, "power")
		var colour: Color = AURA_COLOURS[kind]
		var aura := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 1.25
		cone.bottom_radius = 1.25
		cone.height = 5.0
		cone.radial_segments = 20
		cone.rings = 1
		cone.cap_top = false
		cone.cap_bottom = false
		aura.mesh = cone
		aura.material_override = _shader("people_beacon", {"colour": colour, "base": -1.5, "height": 3.4, "body": 0.42, "rings": 0.5,
			"ring_gap": 0.9, "ring_speed": 1.3, "contact": 1.0, "contact_width": 0.35, "bright": 1.5, "strength": AURA_STRENGTH})
		aura.position = node.position + Vector3.UP * 1.0
		aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		aura.visibility_range_end = ITEM_DRAW_RANGE
		add_child(aura)
		extra["aura"] = aura
		var halo := MeshInstance3D.new()
		halo.mesh = flat_mesh
		halo.material_override = _shader("people_fx", {"colour": colour, "alpha": HALO_ALPHA, "shape": 0, "pulse": 0.35})
		halo.scale = Vector3.ONE * HALO_SIZE
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.visibility_range_end = ITEM_DRAW_RANGE
		halo.position = node.position + Vector3.UP * 1.6
		add_child(halo)
		extra["halo"] = halo
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.visibility_range_end == 0.0:
			mesh.visibility_range_end = ITEM_DRAW_RANGE
	if not ENABLED:
		for child in node.get_children():
			if child is Node3D:
				child.visible = false
		for key in ["aura", "halo"]:
			if extra.has(key):
				extra[key].visible = false
	item_of[node] = extra
	extras.append(extra)


## Something was thrown into the sky (`_launch`): a nisse or a car. It twinkles where it disappears.
func launched(node: Node3D) -> void:
	if not ENABLED:
		return
	_burst(node.position + Vector3.UP * 1.2, Color("f4f1ea"), 26, 7.0, 0.7, 0.3, 14.0)
	var twinkle := main.create_tween()
	twinkle.tween_interval(1.26)
	twinkle.tween_callback(func(): _flash(node.position, Color("fff2c0"), 2, 9.0, 0.45))


## A cone was knocked away (`_knock`).
func knocked(node: Node3D) -> void:
	if not ENABLED:
		return
	_burst(node.position + Vector3.UP * 0.3, Color("ff8a3d"), 12, 5.0, 0.45, 0.2, 16.0)
	_burst(node.position + Vector3.UP * 0.2, Color("eef4ff"), 10, 3.5, 0.5, 0.26, 9.0)


## A power-up was collected (`_take`): a ring opens, sparks fly up.
func taken(item: Dictionary) -> void:
	if not ENABLED:
		return
	var colour: Color = AURA_COLOURS.get(item["kind"], Color.WHITE)
	var at: Vector3 = item["node"].position
	_burst(at, colour.lightened(0.35), 34, 8.0, 0.75, 0.28, 10.0)
	_flash(at, colour, 1, 7.0, 0.4)
	_flash(at, colour.lightened(0.5), 2, 5.0, 0.3)


# ------------------------------------------------------------------------------------------- effects

func _make_burst() -> GPUParticles3D:
	var node := GPUParticles3D.new()
	node.one_shot = true
	node.emitting = false
	node.explosiveness = 0.95
	node.local_coords = false
	node.visibility_aabb = AABB(Vector3(-30, -15, -30), Vector3(60, 45, 60))
	var motion := ParticleProcessMaterial.new()
	motion.direction = Vector3.UP
	motion.spread = 75.0
	motion.damping_min = 1.0
	motion.damping_max = 2.5
	motion.scale_min = 0.5
	motion.scale_max = 1.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.7, 0.8))
	shrink.add_point(Vector2(1.0, 0.0))
	var shrink_texture := CurveTexture.new()
	shrink_texture.curve = shrink
	motion.scale_curve = shrink_texture
	node.process_material = motion
	var flake := QuadMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	flake.material = material
	node.draw_pass_1 = flake
	return node


## A one-shot puff of flakes.
func _burst(at: Vector3, colour: Color, amount: int, speed: float, life: float, size: float, gravity: float) -> void:
	var node: GPUParticles3D = fx_pool[fx_next % fx_pool.size()]
	fx_next += 1
	node.amount = amount
	node.lifetime = life
	var motion: ParticleProcessMaterial = node.process_material
	motion.initial_velocity_min = speed * 0.4
	motion.initial_velocity_max = speed
	motion.gravity = Vector3(0, -gravity, 0)
	motion.color = colour
	node.draw_pass_1.size = Vector2(size, size)
	node.global_position = at
	node.restart()


## A flat shape that faces the camera, grows and fades. Shape 1 is a ring, 2 a star.
func _flash(at: Vector3, colour: Color, shape: int, size: float, seconds: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = flat_mesh
	var material := _shader("people_fx", {"colour": colour, "alpha": 1.0, "shape": shape})
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = at
	node.scale = Vector3.ONE * size * 0.25
	add_child(node)
	var grow := create_tween().set_parallel()
	grow.tween_property(node, "scale", Vector3.ONE * size, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	grow.tween_method(func(a: float): material.set_shader_parameter("alpha", a), 1.0, 0.0, seconds).set_ease(Tween.EASE_IN)
	grow.chain().tween_callback(node.queue_free)


# ----------------------------------------------------------------------------------------- per frame

func _physics_process(_dt: float) -> void:
	if not placed:
		_place_all()


func _process(dt: float) -> void:
	if not ENABLED or main == null or main.camera == null:
		return
	clock += dt
	if not signs.is_empty():
		_fit_signs()
	var bus: Bus = main.bus
	spray.emitting = main.state == main.State.PLAY and bus.slow_factor < 1.0 and absf(bus.speed) > 3.0
	if spray.emitting:
		spray.global_transform = Transform3D(bus.global_transform.basis, bus.global_position + bus.forward() * bus.vehicle["hit_length"] * 0.5 + Vector3.UP * 0.4)
	if main.round_clock < last_round_clock:  # A new round: everybody is back on their spot.
		for site in sites:
			for person in site["stop"]["people"]:
				person["leap"] = 0.0
				person["mood"] = 0.0
				_pose_person(person, 0.0, Vector3.ZERO)
	last_round_clock = main.round_clock
	var eye: Vector3 = main.camera.global_position
	var bus_at: Vector3 = main.bus.global_position
	for site in sites:
		if eye.distance_squared_to(site["stop"]["pos"]) > ANIMATE_RANGE * ANIMATE_RANGE:
			continue
		for person in site["stop"]["people"]:
			if not person["node"].visible:
				continue
			var wanted := 1.0 if site["excited"] else 0.0
			person["mood"] = move_toward(person["mood"], wanted, dt * (2.2 + person["seed"] * 0.02))
			_pose_person(person, dt, bus_at)
	_animate_items(dt)


## Sets the pose of one passenger: waiting in the cold, cheering for the bus, or in the air on the way in.
func _pose_person(person: Dictionary, _dt: float, bus_at: Vector3) -> void:
	var rig: Rig = person["rig"]
	var node: Node3D = person["node"]
	var model: Node3D = person["model"]
	var t: float = clock + person["seed"]
	var mood: float = person["mood"]
	var size: float = person["size"]
	var leap: float = person["leap"] if node.position.distance_squared_to(person["spot"]) > 0.0025 else 0.0
	person["leap"] = leap
	if leap > 0.0:  # Head first into the bus, arms out.
		var dive := smoothstep(0.0, 0.5, leap)
		model.transform = Transform3D(Basis(Vector3.RIGHT, dive * 1.2).scaled(Vector3.ONE * size), Vector3.ZERO)
		rig.lift(0.0)
		rig.turn("torso", 0.0, 0.0, 0.0)
		rig.turn("head", -30.0 * dive, 0.0, 0.0)
		rig.arm(true, -60.0, 0.0)
		rig.arm(false, -60.0, 0.0)
		rig.leg(true, -35.0 + sin(t * 40.0) * 30.0)
		rig.leg(false, -35.0 - sin(t * 40.0) * 30.0)
		return
	var sit: float = (1.0 - mood) if person["sit"] else 0.0
	var seat := BENCH_SEAT / size  # Bench height in model units.
	# Waiting: weight from foot to foot, a look around, now and then a stamp against the cold.
	var sway := sin(t * 0.9) * 2.5 * (1.0 - mood)
	var stamp := maxf(sin(t * 0.37 + person["seed"]) - 0.72, 0.0) / 0.28 * (1.0 - mood) * (1.0 - sit)
	var step_left := maxf(sin(t * 9.0), 0.0) * stamp
	var step_right := maxf(-sin(t * 9.0), 0.0) * stamp
	# Cheering: style 0 jumps with both arms up, 1 waves one arm, 2 waves both and bounces.
	var style: int = person["style"]
	var beat := t * (8.5 + style)
	var hop := absf(sin(beat * 0.5)) * mood * (HOP_HEIGHT / size) * (1.0 if style != 1 else 0.35)
	var look := sin(t * 0.43) * 28.0 * (1.0 - mood)
	if bus_at != Vector3.ZERO:
		var to_bus := bus_at - node.position
		to_bus.y = 0.0
		if to_bus.length_squared() < 140.0 * 140.0 and to_bus.length_squared() > 1.0:
			var facing: Vector3 = node.global_transform.basis.z
			var angle := facing.signed_angle_to(to_bus, Vector3.UP)
			var near := clampf(1.3 - to_bus.length() / 110.0, 0.0, 1.0)
			look = lerpf(look, clampf(rad_to_deg(angle), -75.0, 75.0), maxf(near, mood))
	model.transform = Transform3D(Basis().scaled(Vector3.ONE * size), Vector3.ZERO)
	rig.lift(hop + stamp * 0.012 - sit * (0.15 - seat))
	rig.turn("torso", sin(t * 1.7) * 1.5 + mood * sin(beat) * 3.0, 0.0, sway)
	rig.turn("head", -6.0 * mood + sin(t * 1.1) * 2.0, look, -sway * 0.6)
	rig.leg(true, lerpf(step_left * 38.0 + mood * hop * size * 30.0, 78.0, sit), mood * 6.0)
	rig.leg(false, lerpf(step_right * 38.0 + mood * hop * size * 30.0, 78.0, sit), mood * 6.0)
	var hang := 50.0 + sin(t * 1.7) * 4.0 - stamp * 14.0
	var left_down := hang
	var right_down := hang
	var left_swing := stamp * 25.0
	var right_swing := stamp * 25.0
	if style == 0:
		left_down = lerpf(hang, -55.0 + sin(beat) * 12.0, mood)
		right_down = lerpf(hang, -55.0 - sin(beat) * 12.0, mood)
	elif style == 1:
		left_down = lerpf(hang, -38.0 + sin(beat * 1.3) * 30.0, mood)
	else:
		left_down = lerpf(hang, -30.0 + sin(beat * 1.2) * 34.0, mood)
		right_down = lerpf(hang, -30.0 + sin(beat * 1.2 + 2.0) * 34.0, mood)
	if person["hold"] == "left":
		left_down = person["hold_angle"] - mood * (12.0 + sin(beat) * 10.0)
		left_swing = 0.0
	elif person["hold"] == "right":
		right_down = person["hold_angle"]
		right_swing = 0.0
		if style == 0:
			left_down = lerpf(hang, -40.0 + sin(beat * 1.3) * 30.0, mood)
	rig.arm(true, left_down, left_swing)
	rig.arm(false, right_down, right_swing)


func _animate_items(dt: float) -> void:
	var eye: Vector3 = main.camera.global_position
	var playing: bool = main.state == main.State.PLAY
	for extra in extras:
		var node: Node3D = extra["node"]
		if extra.has("aura"):
			extra["aura"].visible = node.visible
			extra["halo"].visible = node.visible
			extra["halo"].position = node.position
		if not extra.has("actor"):
			continue
		var actor: Dictionary = extra["actor"]
		if not node.visible or eye.distance_squared_to(node.position) > ANIMATE_RANGE * ANIMATE_RANGE:
			continue
		var item: Dictionary = _item_for(node)
		var flying: bool = not item.is_empty() and not item["active"]
		if not flying and (absf(node.rotation.x) > 0.001 or absf(node.rotation.z) > 0.001):
			node.rotation.x = 0.0  # Back on his feet after a flight.
			node.rotation.z = 0.0
		var speed := 0.0
		if playing and not flying and not item.is_empty() and absf(item["along"] - main.offset_now) <= 120.0:
			speed = absf(cos(main.round_clock / 0.9)) * 5.0 / 0.9
		actor["phase"] += dt * (speed * 3.4 if not flying else 0.0)
		# The game turns him on the spot at each end of his walk. Ease that turn here.
		var jump := wrapf(node.rotation.y - actor["last_yaw"], -PI, PI)
		actor["last_yaw"] = node.rotation.y
		actor["yaw"] = 0.0 if flying else move_toward(wrapf(actor["yaw"] - jump, -PI, PI), 0.0, dt * 9.0)
		actor["model"].rotation.y = actor["yaw"]
		_pose_nisse(actor, speed, clock if flying else -1.0)


func _item_for(node: Node3D) -> Dictionary:
	var extra: Dictionary = item_of[node]
	if not extra.has("item"):
		for item in main.items:
			if item["node"] == node:
				extra["item"] = item
	return extra.get("item", {})


## The nisse walks with short quick steps. In the air (`flail` is the clock) he rows with arms and legs.
func _pose_nisse(actor: Dictionary, speed: float, flail: float) -> void:
	var rig: Rig = actor["rig"]
	if flail >= 0.0:
		var f := flail * 26.0
		rig.lift(0.0)
		rig.turn("torso", sin(f * 0.5) * 12.0, 0.0, 0.0)
		rig.turn("head", sin(f * 0.7) * 14.0 - 12.0, sin(f * 0.45) * 30.0, 0.0)
		rig.arm(true, -35.0 + sin(f) * 55.0, cos(f) * 40.0)
		rig.arm(false, -35.0 + sin(f + 2.1) * 55.0, cos(f + 2.1) * 40.0)
		rig.leg(true, sin(f * 1.1) * 65.0, 14.0)
		rig.leg(false, -sin(f * 1.1) * 65.0, 14.0)
		return
	var go := clampf(speed / 3.0, 0.0, 1.0)
	var p: float = actor["phase"]
	var idle: float = clock * 1.4 + actor["phase"]
	rig.lift(absf(sin(p)) * 0.035 * go)
	rig.turn("torso", 7.0 * go + sin(idle) * 1.5, sin(p) * 12.0 * go, 0.0)
	rig.turn("head", -4.0 * go, -sin(p) * 8.0 * go + sin(idle * 0.4) * 20.0 * (1.0 - go), sin(p * 2.0) * 3.0 * go)
	rig.leg(true, sin(p) * 52.0 * go)
	rig.leg(false, -sin(p) * 52.0 * go)
	rig.arm(true, 48.0 + sin(idle) * 3.0, -sin(p) * 42.0 * go)
	rig.arm(false, 48.0 + sin(idle) * 3.0, sin(p) * 42.0 * go)
