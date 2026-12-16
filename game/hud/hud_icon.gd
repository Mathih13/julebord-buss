extends Control
## HUD module: small icons drawn as shapes, so they stay sharp at every window size.
## Use as a node (`kind`, `colour`), or call `paint` from the `_draw` of another node.

const Style := preload("res://hud/hud_style.gd")

# All shapes sit in a square from (0, 0) to (1, 1).
const FLAME := [[0.50, 0.02], [0.63, 0.20], [0.76, 0.38], [0.85, 0.58], [0.82, 0.78], [0.69, 0.93], [0.50, 0.99],
	[0.31, 0.93], [0.18, 0.78], [0.15, 0.58], [0.23, 0.42], [0.32, 0.53], [0.38, 0.34], [0.44, 0.18]]
const BOLT := [[0.62, 0.02], [0.16, 0.57], [0.44, 0.57], [0.34, 0.98], [0.84, 0.40], [0.55, 0.40]]
const BODY := [[0.13, 0.98], [0.13, 0.74], [0.20, 0.59], [0.34, 0.50], [0.66, 0.50], [0.80, 0.59], [0.87, 0.74], [0.87, 0.98]]
const ARROW := [[0.5, 0.0], [0.92, 1.0], [0.5, 0.74], [0.08, 1.0]]  # Points up.
const TRIANGLE := [[0.16, 0.5], [0.84, 0.08], [0.84, 0.92]]  # Points left.
const RIBBON_LEFT := [[0.22, 0.0], [0.44, 0.0], [0.56, 0.42], [0.40, 0.50]]
const RIBBON_RIGHT := [[0.78, 0.0], [0.56, 0.0], [0.44, 0.42], [0.60, 0.50]]

var kind := "":
	set(value):
		kind = value
		queue_redraw()
var colour := Style.SNOW:
	set(value):
		colour = value
		queue_redraw()


static func make(icon: String, extent: float, tint := Style.SNOW) -> Control:
	var node: Control = load("res://hud/hud_icon.gd").new()
	node.kind = icon
	node.colour = tint
	node.size = Vector2(extent, extent)
	node.custom_minimum_size = node.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


func _draw() -> void:
	paint(self, kind, Rect2(Vector2.ZERO, size), colour)


static func _shape(points: Array, box: Rect2, turn := 0.0) -> PackedVector2Array:
	var result := PackedVector2Array()
	for p in points:
		var at := Vector2(p[0], p[1])
		if turn != 0.0:
			at = (at - Vector2(0.5, 0.5)).rotated(turn) + Vector2(0.5, 0.5)
		result.append(box.position + at * box.size)
	return result


static func paint(item: CanvasItem, icon: String, box: Rect2, tint: Color, ink := Style.INK) -> void:
	var unit := box.size.x
	var middle := box.get_center()
	match icon:
		"flame":
			Style.fill(item, _shape(FLAME, box), tint)
			var core := Rect2(box.position + box.size * Vector2(0.27, 0.48), box.size * 0.46)
			Style.fill(item, _shape(FLAME, core), tint.lightened(0.55))
		"bolt":
			Style.fill(item, _shape(BOLT, box), tint)
		"person":
			item.draw_circle(box.position + box.size * Vector2(0.5, 0.25), unit * 0.2, tint, true, -1.0, true)
			Style.fill(item, _shape(BODY, box), tint)
		"burst":
			var star := PackedVector2Array()
			for i in 16:
				var reach := 0.5 if i % 2 == 0 else 0.27
				if i % 4 == 0:
					reach = 0.42
				star.append(middle + Vector2.from_angle(TAU * i / 16.0 - 0.2) * unit * reach)
			Style.fill(item, star, tint)
		"star":
			var points := PackedVector2Array()
			for i in 10:
				var reach := 0.5 if i % 2 == 0 else 0.21
				points.append(middle + Vector2.from_angle(TAU * i / 10.0 - PI / 2.0) * unit * reach)
			Style.fill(item, points, tint)
		"heart":
			item.draw_circle(middle + unit * Vector2(-0.2, -0.13), unit * 0.27, tint, true, -1, true)
			item.draw_circle(middle + unit * Vector2(0.2, -0.13), unit * 0.27, tint, true, -1, true)
			Style.fill(item, _shape([[0.07, 0.51], [0.5, 0.31], [0.93, 0.51], [0.5, 0.96]], box), tint)
		"warning":
			Style.fill(item, _shape([[0.5, 0.01], [1, 0.92], [0, 0.92]], box), tint)
			item.draw_line(middle + Vector2(0, -unit * 0.19), middle + Vector2(0, unit * 0.1), ink, unit * 0.12, true)
			item.draw_circle(middle + Vector2(0, unit * 0.26), unit * 0.066, ink, true, -1, true)
		"clock":
			var centre := box.position + box.size * Vector2(0.5, 0.56)
			item.draw_arc(centre, unit * 0.36, 0.0, TAU, 40, tint, unit * 0.11, true)
			item.draw_line(centre, centre + Vector2(0, -unit * 0.22), tint, unit * 0.1, true)
			item.draw_line(centre, centre + Vector2(unit * 0.15, unit * 0.06), tint, unit * 0.1, true)
			item.draw_line(box.position + box.size * Vector2(0.38, 0.04), box.position + box.size * Vector2(0.62, 0.04), tint, unit * 0.1, true)
		"stop":
			# A bus stop sign: the front of a bus on a square plate.
			item.draw_style_box(Style.flat(tint, int(unit * 0.18)), box)
			var body := Rect2(box.position + box.size * Vector2(0.22, 0.16), box.size * Vector2(0.56, 0.6))
			item.draw_style_box(Style.flat(ink, int(unit * 0.1)), body)
			var glass := Rect2(box.position + box.size * Vector2(0.29, 0.25), box.size * Vector2(0.42, 0.23))
			item.draw_style_box(Style.flat(tint, int(unit * 0.04)), glass)
			item.draw_circle(box.position + box.size * Vector2(0.33, 0.63), unit * 0.045, tint, true, -1.0, true)
			item.draw_circle(box.position + box.size * Vector2(0.67, 0.63), unit * 0.045, tint, true, -1.0, true)
			item.draw_rect(Rect2(box.position + box.size * Vector2(0.27, 0.76), box.size * Vector2(0.13, 0.1)), ink)
			item.draw_rect(Rect2(box.position + box.size * Vector2(0.60, 0.76), box.size * Vector2(0.13, 0.1)), ink)
		"enter":
			var path := PackedVector2Array([box.position + box.size * Vector2(0.78, 0.2), box.position + box.size * Vector2(0.78, 0.58),
				box.position + box.size * Vector2(0.24, 0.58)])
			item.draw_polyline(path, tint, unit * 0.11, true)
			var head := PackedVector2Array([box.position + box.size * Vector2(0.42, 0.4), box.position + box.size * Vector2(0.22, 0.58),
				box.position + box.size * Vector2(0.42, 0.76)])
			item.draw_polyline(head, tint, unit * 0.11, true)
		"cross":
			item.draw_line(box.position, box.end, tint, unit * 0.16, true)
			item.draw_line(box.position + Vector2(unit, 0), box.position + Vector2(0, unit), tint, unit * 0.16, true)
		"circle":
			item.draw_arc(middle, unit * 0.46, 0.0, TAU, 32, tint, unit * 0.15, true)
		"square":
			item.draw_rect(box.grow(-unit * 0.04), tint, false, unit * 0.15, true)
		"triangle":
			Style.stroke(item, _shape([[0.5, 0.02], [1.0, 0.9], [0.0, 0.9]], box), tint, unit * 0.14)
		"left":
			Style.fill(item, _shape(TRIANGLE, box), tint)
		"right":
			Style.fill(item, _shape(TRIANGLE, box, PI), tint)
		"up":
			Style.fill(item, _shape(TRIANGLE, box, PI / 2.0), tint)
		"down":
			Style.fill(item, _shape(TRIANGLE, box, -PI / 2.0), tint)
		"arrow":
			Style.fill(item, _shape(ARROW, box), tint)
		"medal":
			Style.fill(item, _shape(RIBBON_LEFT, box), tint.darkened(0.25))
			Style.fill(item, _shape(RIBBON_RIGHT, box), tint.darkened(0.4))
			item.draw_circle(box.position + box.size * Vector2(0.5, 0.66), unit * 0.33, tint, true, -1.0, true)
			item.draw_arc(box.position + box.size * Vector2(0.5, 0.66), unit * 0.24, 0.0, TAU, 32, tint.darkened(0.22), unit * 0.035, true)
