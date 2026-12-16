extends Control
## HUD module: a comic speech bubble. The tail points at the speaker, also when the bubble is held
## inside the screen. It pops up from the tip of the tail.

const Style := preload("res://hud/hud_style.gd")
const TAIL := 30.0  # Length of the tail.
const TAIL_LEAST := 12.0
const LIFT_SPEED := 0.2  # Share of the way per frame.
const EDGE := 4.0  # Width of the outline.
const CORNER := 24
const MARGIN := 18.0  # Closest the bubble comes to the edge of the screen.
const TOP := 160.0  # Keeps the score, the clock and the next stop in view.
const FONT_SIZE := 31
const POP_SECONDS := 0.2

var words: Label
var tail_x := 60.0  # Where the tail meets the speaker, from the left edge of the bubble.
var reach := TAIL  # Length of the tail now.
var home := Rect2()  # Where the bubble is when nothing lifts it.
var lift := 0.0  # Extra height, so two bubbles do not cover each other. hud_view.gd sets it.
var lift_shown := 0.0
var skin: StyleBoxFlat
var shade: StyleBoxFlat


func setup(text: String, order: int) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	words = Style.label(text, Style.display(), FONT_SIZE, Style.INK)
	words.position = Vector2(24, 9)
	add_child(words)
	size = words.get_minimum_size() + Vector2(48, 22)
	skin = Style.flat(Color.WHITE, CORNER, Style.INK, int(EDGE))
	shade = Style.flat(Color(0.0, 0.0, 0.0, 0.28), CORNER)
	rotation = deg_to_rad(-2.5 if order % 2 == 0 else 2.0)  # Fixed by order, so runs repeat.
	scale = Vector2(0.3, 0.3)
	var pop := create_tween()
	pop.tween_property(self, "scale", Vector2.ONE, POP_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Puts the tip of the tail on a point of the screen.
func place(at: Vector2, avoid := Rect2()) -> void:
	var screen := get_viewport_rect().size
	var left := clampf(at.x - size.x * 0.32, MARGIN, maxf(screen.x - size.x - MARGIN, MARGIN))
	home = Rect2(left, maxf(at.y - size.y - TAIL, TOP), size.x, size.y)
	if avoid.has_area() and home.grow(10.0).intersects(avoid):
		# Keep both the stop name and the driver's remark visible during a jump.
		left = avoid.end.x + 16 if avoid.end.x + size.x + 32 < screen.x else avoid.position.x - size.x - 16
		home.position.x = left
	lift_shown = lerpf(lift_shown, lift, LIFT_SPEED)
	position = Vector2(left, maxf(home.position.y - lift_shown, TOP))
	var wanted := clampf(at.x - left, CORNER + 4.0, size.x - CORNER - 4.0)
	var length := maxf(at.y - position.y - size.y, TAIL_LEAST)
	if lift_shown > 1.0:
		length = TAIL_LEAST  # A long tail would cross the text of the bubble below.
	if absf(wanted - tail_x) > 0.5 or absf(length - reach) > 0.5:
		tail_x = wanted
		reach = length
		queue_redraw()
	pivot_offset = Vector2(tail_x, size.y + reach)


func _draw() -> void:
	var body := Rect2(Vector2.ZERO, size)
	var lean := 18.0 if tail_x < size.x * 0.5 else -18.0  # The root of the tail sits towards the middle of the bubble.
	var root := clampf(tail_x + lean, CORNER + 15.0, size.x - CORNER - 15.0)
	var tip := Vector2(tail_x, size.y + reach)
	var from := Vector2(root - 14.0, size.y - EDGE * 0.5)
	var to := Vector2(root + 14.0, size.y - EDGE * 0.5)
	var drop := Vector2(0, 7)
	draw_style_box(shade, Rect2(drop, size))
	draw_colored_polygon(PackedVector2Array([from + drop, tip + drop, to + drop]), shade.bg_color)
	draw_style_box(skin, body)
	var lift := Vector2(0, EDGE)
	Style.fill(self, PackedVector2Array([from - lift, tip, to - lift]), Color.WHITE)
	draw_polyline(PackedVector2Array([from, tip, to]), Style.INK, EDGE, true)
