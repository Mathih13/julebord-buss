class_name Minimap
extends Control
## North-up map that follows the bus and shows the real streets.

const SIZE := 300.0
const RANGE := 650.0  # Metres from the centre to the edge.

var game: Node
var streets := []  # {points: PackedVector2Array, middle: Vector2}
var route := PackedVector2Array()


func setup(owner_game: Node, data: Dictionary) -> void:
	game = owner_game
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	clip_contents = true
	for line in data["map_lines"]:
		var points := PackedVector2Array()
		for p in line:
			points.append(Vector2(p[0], p[1]))
		streets.append({"points": points, "middle": points[points.size() / 2]})
	for p in data["path"]:
		route.append(Vector2(p[0], p[1]))


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.07, 0.14, 0.78))
	var centre := Vector2(game.bus.global_position.x, game.bus.global_position.z)
	var zoom := SIZE * 0.5 / RANGE
	var to_map := Transform2D(0.0, Vector2(zoom, zoom), 0.0, size * 0.5 - centre * zoom)
	for street in streets:
		if street["middle"].distance_to(centre) < RANGE * 2.2:
			draw_polyline(to_map * street["points"], Color(1, 1, 1, 0.28), 1.5)
	draw_polyline(to_map * route, Color("ffd23f"), 3.0, true)
	for stop in game.stops:
		if stop["restock"] <= 0.0:
			draw_circle(to_map * Vector2(stop["pos"].x, stop["pos"].z), 6.0, Color("ffd23f"))
	var nose: Vector3 = -game.bus.global_transform.basis.z
	var forward := Vector2(nose.x, nose.z).normalized()
	var side := forward.orthogonal()
	var at := size * 0.5
	draw_colored_polygon(PackedVector2Array([at + forward * 13.0, at + side * 8.0 - forward * 8.0, at - side * 8.0 - forward * 8.0]), Color("ff3b4e"))
