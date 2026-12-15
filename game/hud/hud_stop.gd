extends Control
## A pin over the actual stop, drawn in canvas space so it stays sharp in fog and bright snow.
const Style := preload("res://hud/hud_style.gd")
const Icon := preload("res://hud/hud_icon.gd")
var plate := Style.panel(15, Style.PANEL_SOLID, Style.GOLD)
var badge := Style.flat(Style.GOLD, 9)
var title := ""
var passengers := ""

func track(stop: Dictionary, camera: Camera3D) -> void:
	var at: Vector3 = stop.pos + Vector3.UP * 9.0
	var gap := camera.global_position.distance_to(at)
	visible = stop.restock <= 0.0 and gap < 425.0 and not camera.is_position_behind(at)
	if not visible:
		return
	if title != stop.name or passengers != str(stop.count):
		title = stop.name
		passengers = str(stop.count)
		size = Vector2(ceilf(Style.narrow().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x) + 113, 58)
		pivot_offset = Vector2(size.x * 0.5, 72)
		queue_redraw()
	var anchor := camera.unproject_position(at)
	anchor.y = minf(anchor.y, 389.0)
	position = (anchor - pivot_offset).round()
	scale = Vector2.ONE * lerpf(1.0, 0.78, smoothstep(60, 340, gap))
	modulate.a = smoothstep(13, 25, gap) * (1.0 - smoothstep(350, 425, gap))
	# Fade as it passes under the top row of instruments or goes off screen.
	modulate.a *= smoothstep(255, 326, anchor.y) * smoothstep(0, size.x * 0.5, minf(anchor.x, get_parent().size.x - anchor.x))

func _draw() -> void:
	draw_style_box(plate, Rect2(Vector2.ZERO, size))
	var x := size.x * 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(x-14, 57), Vector2(x, 72), Vector2(x+14, 57)]), Style.GOLD)
	draw_string(Style.narrow(), Vector2(18, 41), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Style.SNOW)
	draw_style_box(badge, Rect2(size.x - 75, 8, 66, 42))
	Icon.paint(self, "person", Rect2(size.x - 68, 17, 23, 23), Style.INK)
	draw_string(Style.display(), Vector2(size.x - 41, 40), passengers, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Style.INK)
