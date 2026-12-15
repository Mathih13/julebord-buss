class_name Minimap
extends Control
## North-up map that follows the bus, drawn like a transit map: the streets faint, the route as one
## strong line, the stops as dots that fill in when they are served, the bus as an arrow.

const Style := preload("res://hud/hud_style.gd")
const SIZE := 300.0
const RANGE := 650.0  # Metres from the centre to the edge.
const ZOOM := SIZE * 0.5 / RANGE  # Pixels per metre.
const CORNER := 30
const STREET := Color(0.18, 0.21, 0.3)  # Not see-through: where two streets meet, nothing adds up.
const STREET_WIDTH := 1.5  # On the map.
const STREET_SOFT := 0.8  # Soft edge on each side.
const ROUTE := Color("ffd23f")
const ROUTE_DRIVEN := Color("8d7a3a")
const ROUTE_WIDTH := 5.0
const CASING := Color("0a1022")
const STOP_RADIUS := 7.5
const ARROW := Color("ff4558")
const ARROW_LENGTH := 15.0

var game: Node
var streets: MeshInstance2D  # Every street in one mesh, in metres. It moves under the bus. One draw call.
var route := PackedVector2Array()
var route_along := PackedFloat32Array()  # Metres from the start for each point of the route.
var canvas: Control
var seen := []


func setup(owner_game: Node, data: Dictionary) -> void:
	game = owner_game
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var along := 0.0
	for i in data["path"].size():
		var at := Vector2(data["path"][i][0], data["path"][i][1])
		if i > 0:
			along += at.distance_to(route[i - 1])
		route.append(at)
		route_along.append(along)

	# The glass holds the picture inside its rounded shape. The frame lies on top.
	var shadow := Panel.new()
	shadow.set_anchors_preset(Control.PRESET_FULL_RECT)
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var under := StyleBoxFlat.new()
	under.bg_color = Color.TRANSPARENT
	under.draw_center = false
	under.set_corner_radius_all(CORNER)
	under.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	under.shadow_size = 16
	under.shadow_offset = Vector2(0, 6)
	shadow.add_theme_stylebox_override("panel", under)
	add_child(shadow)
	var glass := Panel.new()
	glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var night := StyleBoxFlat.new()
	night.bg_color = Color(0.031, 0.051, 0.118, 0.95)
	night.set_corner_radius_all(CORNER)
	night.corner_detail = 12
	glass.add_theme_stylebox_override("panel", night)
	glass.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	add_child(glass)
	streets = MeshInstance2D.new()
	streets.mesh = _street_mesh(data["map_lines"])
	streets.scale = Vector2(ZOOM, ZOOM)
	glass.add_child(streets)
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	canvas.draw.connect(_draw_map)
	glass.add_child(canvas)
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge := StyleBoxFlat.new()
	edge.draw_center = false
	edge.set_corner_radius_all(CORNER)
	edge.corner_detail = 12
	edge.border_color = Color(0.45, 0.56, 0.88, 0.6)
	edge.set_border_width_all(3)
	frame.add_theme_stylebox_override("panel", edge)
	add_child(frame)


func _process(_dt: float) -> void:
	if not is_visible_in_tree():
		return
	streets.position = size * 0.5 - Vector2(game.bus.global_position.x, game.bus.global_position.z) * ZOOM
	# The picture only changes when the bus moves or turns, or a stop is served.
	var at: Vector3 = game.bus.global_position
	var now := [snappedf(at.x, 0.2), snappedf(at.z, 0.2), snappedf(game.bus.global_rotation.y, 0.01), game.last_served,
		floori(Time.get_ticks_msec() * 0.01)]  # The last one keeps the pulse of the next stop alive.
	if now != seen:
		seen = now
		canvas.queue_redraw()


## One mesh for every street of the city. Each piece is a strip with a soft edge on both sides.
func _street_mesh(lines: Array) -> ArrayMesh:
	var half := STREET_WIDTH * 0.5 / ZOOM
	var across := [-half - STREET_SOFT / ZOOM, -half, half, half + STREET_SOFT / ZOOM]
	var clear := Color(STREET, 0.0)
	var tints := [clear, STREET, STREET, clear]
	var points := PackedVector2Array()
	var colours := PackedColorArray()
	var corners := PackedInt32Array()
	for line in lines:
		for i in line.size() - 1:
			var from := Vector2(line[i][0], line[i][1])
			var to := Vector2(line[i + 1][0], line[i + 1][1])
			var side := (to - from).normalized().orthogonal()
			var first := points.size()
			for k in 4:
				points.append(from + side * across[k])
				points.append(to + side * across[k])
				colours.append(tints[k])
				colours.append(tints[k])
			for k in 3:
				var a := first + k * 2
				corners.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _draw_map() -> void:
	var centre := Vector2(game.bus.global_position.x, game.bus.global_position.z)
	var to_map := Transform2D(0.0, Vector2(ZOOM, ZOOM), 0.0, size * 0.5 - centre * ZOOM)

	# Only the part of the route near the bus is drawn. The driven part is dimmed.
	var here: float = game.curve.get_closest_offset(game.bus.global_position) / game.curve.get_baked_length() * route_along[-1]
	var ahead := PackedVector2Array()
	var behind := PackedVector2Array()
	for i in route.size():
		if absf(route_along[i] - here) > RANGE * 3.0:
			continue
		if route_along[i] <= here:
			behind.append(route[i])
		else:
			if ahead.is_empty():
				behind.append(centre)
				ahead.append(centre)
			ahead.append(route[i])
	if behind.size() > 1:
		canvas.draw_polyline(to_map * behind, CASING, ROUTE_WIDTH + 4.0, true)
	if ahead.size() > 1:
		canvas.draw_polyline(to_map * ahead, CASING, ROUTE_WIDTH + 4.0, true)
	if behind.size() > 1:
		canvas.draw_polyline(to_map * behind, ROUTE_DRIVEN, ROUTE_WIDTH, true)
	if ahead.size() > 1:
		canvas.draw_polyline(to_map * ahead, ROUTE, ROUTE_WIDTH, true)

	var next: Dictionary = game._next_stop()
	for stop in game.stops:
		var spot: Vector2 = to_map * Vector2(stop["pos"].x, stop["pos"].z)
		if spot.x < -20.0 or spot.y < -20.0 or spot.x > size.x + 20.0 or spot.y > size.y + 20.0:
			continue
		var served: bool = stop["restock"] > 0.0
		if is_same(stop, next) and not served:
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 220.0)
			Style.dot(canvas, spot, STOP_RADIUS + 5.0 + pulse * 4.0, Color(ROUTE, 0.3 - pulse * 0.18))
		Style.dot(canvas, spot, STOP_RADIUS + 2.0, CASING)
		Style.dot(canvas, spot, STOP_RADIUS, ROUTE if served else Color.WHITE)
		if not served:
			Style.dot(canvas, spot, STOP_RADIUS - 3.2, CASING)

	var nose: Vector3 = -game.bus.global_transform.basis.z
	var forward := Vector2(nose.x, nose.z).normalized()
	var side := forward.orthogonal()
	var at := size * 0.5
	var arrow := PackedVector2Array([at + forward * ARROW_LENGTH, at + side * ARROW_LENGTH * 0.72 - forward * ARROW_LENGTH * 0.8,
		at - forward * ARROW_LENGTH * 0.38, at - side * ARROW_LENGTH * 0.72 - forward * ARROW_LENGTH * 0.8])
	var closed := arrow.duplicate()
	closed.append(arrow[0])
	closed.append(arrow[1])
	canvas.draw_polyline(closed, Color.WHITE, 6.0, true)
	canvas.draw_colored_polygon(arrow, ARROW)
	canvas.draw_polyline(closed, ARROW, 1.2, true)
